# frozen_string_literal: true

module Amanuensis
  # Backs the topic footer button that puts a forum topic on the list of agenda
  # candidates. The browser sends only a note; the topic and the writer are
  # read from Discourse, so neither can be forged.
  #
  # Reads are cached briefly because a writer's every topic view asks. The
  # access checks always run first, and a removal never trusts the cache: an
  # admin may have scheduled the topic since it was filled.
  class AgendaFlagsApiController < Amanuensis::ApiController
    before_action :ensure_writer
    before_action :load_topic

    UPSTREAM_PATH = "/v1/plugin/agenda-candidates"
    CACHE_TTL = 60.seconds
    WRITE_LIMIT_PER_HOUR = 20
    NOT_LISTED = { "state" => "none", "note" => nil, "flagged_by_username" => nil }.freeze

    def show
      cached = Rails.cache.read(cache_key)
      return render(json: cached) if cached

      flag = fetch_flag
      return render_upstream_failure unless flag

      Rails.cache.write(cache_key, flag, expires_in: CACHE_TTL)
      render json: flag
    end

    def create
      limit_writes!

      # note is always sent, as null when blank: the API treats a missing note
      # as "erase it". Braces are load-bearing -- see UploadsApiController.
      result =
        ApiClient.admin.post(
          UPSTREAM_PATH,
          {
            discourse_topic_id: @topic.id,
            title: @topic.title,
            url: @topic.url,
            note: params[:note].to_s.presence,
            flagged_by_user_id: current_user.id,
            flagged_by_username: current_user.username,
          },
        )

      flag = result.ok? ? parse_flag(result.body) : nil
      return render_upstream_failure(result) unless flag
      return render_scheduled if flag["state"] == "scheduled"

      Rails.cache.delete(cache_key)
      render json: flag
    end

    def destroy
      limit_writes!

      flag = fetch_flag
      return render_upstream_failure unless flag
      return render_scheduled if flag["state"] == "scheduled"

      if flag["state"] == "pending"
        result = ApiClient.admin.delete(by_topic_path)
        # 404 means somebody else removed it first, which is what was asked.
        return render_upstream_failure(result) unless result.ok? || result.status == 404
      end

      Rails.cache.delete(cache_key)
      render json: NOT_LISTED
    end

    private

    def load_topic
      @topic = Topic.find_by(id: params[:topic_id])
      raise Discourse::NotFound if @topic.nil?

      guardian.ensure_can_see!(@topic)
      raise Discourse::InvalidAccess if @topic.private_message?
    end

    def limit_writes!
      RateLimiter.new(
        current_user,
        "amanuensis-agenda-flag",
        WRITE_LIMIT_PER_HOUR,
        1.hour,
      ).performed!
    end

    def by_topic_path
      "#{UPSTREAM_PATH}/by-topic/#{@topic.id}"
    end

    def cache_key
      "amanuensis:agenda-flag:v1:#{@topic.id}"
    end

    # Returns nil when the state cannot be read, which must never be mistaken
    # for "not listed": saving on that assumption would erase an existing note.
    def fetch_flag
      result = ApiClient.admin.get(by_topic_path)
      return NOT_LISTED if result.status == 404

      flag = result.ok? ? parse_flag(result.body) : nil
      log_upstream_failure(result) unless flag
      flag
    end

    def parse_flag(body)
      return nil unless body.is_a?(Hash)

      case body["status"]
      when "pending", "scheduled"
        {
          "state" => body["status"],
          "note" => body["note"],
          "flagged_by_username" => body["flagged_by_username"],
        }
      when "discussed"
        NOT_LISTED
      end
    end

    def render_scheduled
      Rails.cache.delete(cache_key)
      render json: { errors: [I18n.t("amanuensis.agenda.errors.scheduled")] }, status: :conflict
    end

    def render_upstream_failure(result = nil)
      log_upstream_failure(result) if result
      render json: { errors: [I18n.t("amanuensis.agenda.errors.upstream")] }, status: :bad_gateway
    end

    def log_upstream_failure(result)
      Rails.logger.warn(
        "Amanuensis agenda suggestion: upstream status #{result.status || "none"} #{result.error}",
      )
    end
  end
end
