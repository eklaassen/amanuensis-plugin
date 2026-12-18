# frozen_string_literal: true

require "rails_helper"
require_relative "../../support/plugin_contract"

RSpec.describe Amanuensis::AgendaFlagsApiController, type: :request do
  fab!(:user)
  fab!(:admin)
  fab!(:group)
  fab!(:other_group, :group)
  fab!(:topic)

  let(:store) { ActiveSupport::Cache::MemoryStore.new }
  let(:base_url) { "https://amanuensis.example.com/v1/plugin/agenda-candidates" }
  let(:flag_path) { "/amanuensis/api/topics/#{topic.id}/agenda-flag" }

  before do
    SiteSetting.amanuensis_enabled = true
    SiteSetting.amanuensis_api_url = "https://amanuensis.example.com"
    SiteSetting.amanuensis_api_secret = "read-secret"
    SiteSetting.amanuensis_admin_key = "admin-secret"
    SiteSetting.amanuensis_viewing_group = ""
    SiteSetting.amanuensis_writing_group = group.name
    group.add(user)
    allow(Rails).to receive(:cache).and_return(store)
    RateLimiter.enable
  end

  after { RateLimiter.disable }

  # The secret each upstream route expects, resolved from the vendored contract
  # rather than written down here, so a tier change breaks every stub.
  def auth_header(method, path)
    credential = Amanuensis::PluginContractFixture.credential_for(method: method, path: path)
    secret =
      (
        if credential == :admin
          SiteSetting.amanuensis_admin_key
        else
          SiteSetting.amanuensis_api_secret
        end
      )
    { "Authorization" => "Bearer #{secret}" }
  end

  def json_response(status, body)
    { status: status, headers: { "Content-Type" => "application/json" }, body: body.to_json }
  end

  def candidate(overrides = {})
    {
      "status" => "pending",
      "agenda_id" => nil,
      "note" => "Worth twenty minutes",
      "flagged_by_username" => "mira",
    }.merge(overrides)
  end

  def stub_read(body: candidate, status: 200)
    stub_request(:get, "#{base_url}/by-topic/#{topic.id}").with(
      headers: auth_header("GET", "/v1/plugin/agenda-candidates/by-topic/:discourse_topic_id"),
    ).to_return(json_response(status, body))
  end

  def stub_flag(body: candidate, status: 201)
    stub_request(:post, base_url).with(
      headers: auth_header("POST", "/v1/plugin/agenda-candidates"),
    ).to_return(json_response(status, body))
  end

  def stub_unflag(status: 204)
    stub_request(:delete, "#{base_url}/by-topic/#{topic.id}").with(
      headers: auth_header("DELETE", "/v1/plugin/agenda-candidates/by-topic/:discourse_topic_id"),
    ).to_return(status: status, body: status == 204 ? "" : { code: "not_found" }.to_json)
  end

  def upstream_calls
    WebMock::RequestRegistry.instance.requested_signatures.hash.values.sum
  end

  def warm_cache
    stub_read
    sign_in(admin)
    get flag_path
    expect(response.status).to eq(200)
    reset!
  end

  describe "access control" do
    it "blocks an anonymous visitor even when the cache is warm" do
      warm_cache

      expect { get flag_path }.not_to change { upstream_calls }
      expect(response.status).to eq(403)
    end

    it "blocks a signed-in non-writer on every action" do
      group.remove(user)
      sign_in(user)

      get flag_path
      expect(response.status).to eq(403)
      post flag_path, params: { note: "hi" }
      expect(response.status).to eq(403)
      delete flag_path
      expect(response.status).to eq(403)
      expect(upstream_calls).to eq(0)
    end

    it "blocks a writer who cannot see the topic, even when the cache is warm" do
      topic.update!(category: Fabricate(:private_category, group: other_group))
      warm_cache
      sign_in(user)

      expect { get flag_path }.not_to change { upstream_calls }
      expect(response.status).to eq(403)
    end

    it "allows a writer who can see a restricted topic" do
      topic.update!(category: Fabricate(:private_category, group: group))
      stub_read
      sign_in(user)

      get flag_path

      expect(response.status).to eq(200)
    end

    it "blocks a private message, even for a participant" do
      message = Fabricate(:private_message_topic, user: user)
      sign_in(user)

      post "/amanuensis/api/topics/#{message.id}/agenda-flag", params: { note: "hi" }

      expect(response.status).to eq(403)
      expect(upstream_calls).to eq(0)
    end

    it "404s for a topic that does not exist" do
      sign_in(user)

      get "/amanuensis/api/topics/999999999/agenda-flag"

      expect(response.status).to eq(404)
    end

    it "404s when the plugin is disabled" do
      SiteSetting.amanuensis_enabled = false
      sign_in(admin)

      get flag_path

      expect(response.status).to eq(404)
    end
  end

  describe "#show" do
    before { sign_in(user) }

    it "returns a pending suggestion" do
      stub_read

      get flag_path

      expect(response.parsed_body).to eq(
        "state" => "pending",
        "note" => "Worth twenty minutes",
        "flagged_by_username" => "mira",
      )
    end

    # The API sends a null username for a topic reopened in the web app.
    it "returns a pending suggestion that has no forum username" do
      stub_read(body: candidate("flagged_by_username" => nil))

      get flag_path

      expect(response.parsed_body).to include("state" => "pending", "flagged_by_username" => nil)
    end

    it "returns a scheduled suggestion" do
      stub_read(body: candidate("status" => "scheduled", "agenda_id" => "a1"))

      get flag_path

      expect(response.parsed_body["state"]).to eq("scheduled")
    end

    it "treats a discussed topic as not listed" do
      stub_read(body: candidate("status" => "discussed"))

      get flag_path

      expect(response.parsed_body).to eq(
        "state" => "none",
        "note" => nil,
        "flagged_by_username" => nil,
      )
    end

    it "treats an upstream 404 as not listed" do
      stub_read(status: 404, body: { code: "not_found" })

      get flag_path

      expect(response.parsed_body["state"]).to eq("none")
    end

    it "caches a successful read" do
      stub = stub_read

      2.times { get flag_path }

      expect(stub).to have_been_requested.once
    end

    it "answers 502 for an upstream failure and does not cache it" do
      stub_read(status: 500, body: {})
      get flag_path
      expect(response.status).to eq(502)

      stub_read
      get flag_path
      expect(response.status).to eq(200)
      expect(response.parsed_body["state"]).to eq("pending")
    end

    it "does not report a status it does not know as not listed" do
      stub_read(body: candidate("status" => "archived"))

      get flag_path

      expect(response.status).to eq(502)
    end
  end

  describe "#create" do
    before { sign_in(user) }

    def captured_post_body
      captured = nil
      stub_request(:post, base_url)
        .with do |request|
          captured = JSON.parse(request.body)
          true
        end
        .to_return(json_response(201, candidate))
      yield
      captured
    end

    it "sends the topic and the writer from Discourse, matching the contract" do
      body =
        captured_post_body do
          post flag_path,
               params: {
                 note: "Worth twenty minutes",
                 title: "forged",
                 url: "https://evil.example.com",
               }
        end

      expect(body).to eq(
        "discourse_topic_id" => topic.id,
        "title" => topic.title,
        "url" => topic.url,
        "note" => "Worth twenty minutes",
        "flagged_by_user_id" => user.id,
        "flagged_by_username" => user.username,
      )
      expect(
        Amanuensis::PluginContractFixture.schema_violations(
          method: "POST",
          path: "/v1/plugin/agenda-candidates",
          body: body,
        ),
      ).to be_empty
    end

    it "sends an explicit null note when the note is blank" do
      body = captured_post_body { post flag_path, params: { note: "   " } }

      expect(body).to have_key("note")
      expect(body["note"]).to be_nil
    end

    it "uses the admin key and returns the saved suggestion" do
      stub_flag

      post flag_path, params: { note: "Worth twenty minutes" }

      expect(response.status).to eq(200)
      expect(response.parsed_body["state"]).to eq("pending")
    end

    it "clears the cached state" do
      stub_read(status: 404, body: {})
      get flag_path
      stub_flag
      post flag_path, params: { note: "Worth twenty minutes" }
      stub_read

      get flag_path

      expect(response.parsed_body["state"]).to eq("pending")
    end

    it "answers 409 when the topic is already on an agenda, and drops the cache" do
      stub_read
      get flag_path
      stub_flag(status: 200, body: candidate("status" => "scheduled", "already_scheduled" => true))

      post flag_path, params: { note: "too late" }

      expect(response.status).to eq(409)
      expect(response.parsed_body["errors"]).to eq([I18n.t("amanuensis.agenda.errors.scheduled")])
      expect(store.read("amanuensis:agenda-flag:v1:#{topic.id}")).to be_nil
    end

    it "answers 502 when upstream rejects the request" do
      stub_flag(status: 400, body: { code: "validation_failed" })

      post flag_path, params: { note: "hi" }

      expect(response.status).to eq(502)
      expect(response.parsed_body["errors"]).to eq([I18n.t("amanuensis.agenda.errors.upstream")])
    end

    it "limits a non-staff writer to 20 changes an hour, removals included" do
      stub_flag
      stub_read(status: 404, body: {})

      19.times { post flag_path }
      delete flag_path
      expect(response.status).to eq(200)

      post flag_path
      expect(response.status).to eq(429)
    end
  end

  describe "#destroy" do
    before { sign_in(user) }

    it "removes a pending suggestion" do
      stub_read
      unflag = stub_unflag

      delete flag_path

      expect(response.status).to eq(200)
      expect(response.parsed_body["state"]).to eq("none")
      expect(unflag).to have_been_requested
    end

    it "refuses to remove a scheduled topic, even when the cache says pending" do
      stub_read
      get flag_path
      stub_read(body: candidate("status" => "scheduled", "agenda_id" => "a1"))
      unflag = stub_unflag

      delete flag_path

      expect(response.status).to eq(409)
      expect(unflag).not_to have_been_requested
    end

    it "succeeds without a delete call when the topic is not listed" do
      stub_read(status: 404, body: {})
      unflag = stub_unflag

      delete flag_path

      expect(response.status).to eq(200)
      expect(unflag).not_to have_been_requested
    end

    it "counts an upstream 404 on delete as removed" do
      stub_read
      stub_unflag(status: 404)

      delete flag_path

      expect(response.status).to eq(200)
      expect(response.parsed_body["state"]).to eq("none")
    end

    it "does not delete when the state cannot be read" do
      stub_read(status: 500, body: {})
      unflag = stub_unflag

      delete flag_path

      expect(response.status).to eq(502)
      expect(unflag).not_to have_been_requested
    end

    it "clears the cached state" do
      stub_read
      get flag_path
      stub_unflag
      delete flag_path
      stub_read(status: 404, body: {})

      get flag_path

      expect(response.parsed_body["state"]).to eq("none")
    end
  end
end
