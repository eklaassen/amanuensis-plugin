# frozen_string_literal: true

module Amanuensis
  # Backs the discovery-page card and sidebar link (see
  # assets/javascripts/discourse/services/amanuensis-upcoming-meetings.js).
  #
  # Replies are cached briefly because every viewer's page load can ask, but
  # the viewer check always runs first -- a cache warmed by one user must
  # never answer someone who is not allowed to see meetings.
  class UpcomingMeetingsApiController < Amanuensis::ApiController
    before_action :ensure_viewer

    UPSTREAM_PATH = "/v1/plugin/upcoming-meetings"
    DEFAULT_LIMIT = 3
    MAX_LIMIT = 20
    CACHE_TTL = 60.seconds

    # The API contract's eight row fields. Anything else upstream adds is
    # dropped here rather than forwarded to the browser.
    FIELDS = %w[id title starts_at ends_at time_zone status has_agenda url].freeze

    def index
      limit = limit_param
      cached = Rails.cache.read(cache_key(limit))
      return render(json: { meetings: cached }) if cached

      result = Amanuensis::ApiClient.reader.get(UPSTREAM_PATH, { limit: limit })

      if result.ok?
        meetings = Array(result.body["meetings"]).map { |row| serialize_meeting(row) }
        Rails.cache.write(cache_key(limit), meetings, expires_in: CACHE_TTL)
        render json: { meetings: meetings }
      else
        render json: {
                 meetings: [],
                 error:
                   result.error ||
                     "Failed to fetch upcoming meetings (status #{result.status || "unknown"})",
               },
               status: :bad_gateway
      end
    end

    private

    # Blank, non-numeric and fractional values fall back to the default;
    # numbers are clamped, so the API only ever sees a valid integer.
    def limit_param
      value = Integer(params[:limit].to_s, 10, exception: false)
      return DEFAULT_LIMIT if value.nil?

      value.clamp(1, MAX_LIMIT)
    end

    def cache_key(limit)
      "amanuensis:upcoming-meetings:v1:#{limit}"
    end

    def serialize_meeting(row)
      FIELDS.index_with { |field| row[field] }.merge("url" => safe_url(row["url"]))
    end

    # Only a plain http(s) URL is handed to the browser, so the link can
    # never be a javascript: or data: URI.
    def safe_url(value)
      text = value.to_s
      # strip and URI.parse raise on a badly encoded string (which error
      # depends on the Ruby version), so rule that out before either runs.
      return nil unless text.valid_encoding?

      uri = URI.parse(text.strip)
      uri.is_a?(URI::HTTP) && uri.host.present? ? uri.to_s : nil
    rescue URI::Error
      nil
    end
  end
end
