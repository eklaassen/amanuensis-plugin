# frozen_string_literal: true

require "rails_helper"
require_relative "../../support/plugin_contract"

RSpec.describe Amanuensis::UpcomingMeetingsApiController, type: :request do
  fab!(:user)
  fab!(:admin)
  fab!(:group)

  let(:upstream_path) { "/v1/plugin/upcoming-meetings" }
  let(:upstream_url) { "https://amanuensis.example.com#{upstream_path}" }
  let(:store) { ActiveSupport::Cache::MemoryStore.new }

  before do
    SiteSetting.amanuensis_enabled = true
    SiteSetting.amanuensis_api_url = "https://amanuensis.example.com"
    SiteSetting.amanuensis_api_secret = "test-secret"
    SiteSetting.amanuensis_admin_key = "admin-secret"
    SiteSetting.amanuensis_viewing_group = ""
    allow(Rails).to receive(:cache).and_return(store)
  end

  def meeting(overrides = {})
    {
      "id" => "m1",
      "title" => "Writers' room",
      "starts_at" => "2026-12-18T00:00:00.000Z",
      "ends_at" => "2026-12-18T01:00:00.000Z",
      "time_zone" => "America/Chicago",
      "status" => "scheduled",
      "has_agenda" => true,
      "url" => "https://app.example.com/projects/p1/meetings/m1",
    }.merge(overrides)
  end

  def stub_upcoming(meetings: [meeting], limit: 3)
    stub_request(:get, upstream_url).with(query: { "limit" => limit.to_s }).to_return(
      status: 200,
      headers: {
        "Content-Type" => "application/json",
      },
      body: { meetings: meetings }.to_json,
    )
  end

  describe "access control" do
    it "blocks an anonymous visitor" do
      get "/amanuensis/api/upcoming-meetings"
      expect(response.status).to eq(403)
    end

    it "blocks a signed-in user outside the viewing group" do
      sign_in(user)
      get "/amanuensis/api/upcoming-meetings"
      expect(response.status).to eq(403)
    end

    it "allows a member of the viewing group" do
      SiteSetting.amanuensis_viewing_group = group.name
      group.add(user)
      stub_upcoming
      sign_in(user)

      get "/amanuensis/api/upcoming-meetings"

      expect(response.status).to eq(200)
    end

    it "allows staff" do
      stub_upcoming
      sign_in(admin)

      get "/amanuensis/api/upcoming-meetings"

      expect(response.status).to eq(200)
    end

    it "does not serve a cache warmed by staff to a non-viewer" do
      stub_upcoming
      sign_in(admin)
      get "/amanuensis/api/upcoming-meetings"
      expect(response.status).to eq(200)

      sign_in(user)
      get "/amanuensis/api/upcoming-meetings"

      expect(response.status).to eq(403)
      expect(response.body).not_to include("Writers' room")
      expect(WebMock).to have_requested(:get, upstream_url).with(query: { "limit" => "3" }).once
    end
  end

  describe "upstream call" do
    before { sign_in(admin) }

    it "uses the reader credential the contract names for this route" do
      expect(
        Amanuensis::PluginContractFixture.credential_for(method: :get, path: upstream_path),
      ).to eq(:reader)

      stub =
        stub_request(:get, upstream_url).with(
          query: {
            "limit" => "3",
          },
          headers: {
            "Authorization" => "Bearer test-secret",
          },
        ).to_return(
          status: 200,
          headers: {
            "Content-Type" => "application/json",
          },
          body: { meetings: [] }.to_json,
        )

      get "/amanuensis/api/upcoming-meetings"

      expect(response.status).to eq(200)
      expect(stub).to have_been_requested
    end

    {
      nil => "3",
      "" => "3",
      "abc" => "3",
      "1.5" => "3",
      "0" => "1",
      "-5" => "1",
      "7" => "7",
      "20" => "20",
      "99" => "20",
    }.each do |given, sent|
      it "sends limit=#{sent} upstream for limit=#{given.inspect}" do
        stub_upcoming(limit: sent)

        get "/amanuensis/api/upcoming-meetings", params: given.nil? ? {} : { limit: given }

        expect(response.status).to eq(200)
        expect(WebMock).to have_requested(:get, upstream_url).with(query: { "limit" => sent })
      end
    end
  end

  describe "serialization" do
    before { sign_in(admin) }

    it "returns exactly the eight contract fields, in upstream order" do
      stub_upcoming(
        meetings: [
          meeting("id" => "a"),
          meeting("id" => "b", "attendees" => %w[x y], "agenda_text" => "secret plan"),
        ],
      )

      get "/amanuensis/api/upcoming-meetings"

      body = response.parsed_body
      expect(body["meetings"].map { |m| m["id"] }).to eq(%w[a b])
      body["meetings"].each { |m| expect(m.keys).to contain_exactly(*described_class::FIELDS) }
      expect(response.body).not_to include("secret plan")
    end

    it "passes through an empty title and a false has_agenda" do
      stub_upcoming(meetings: [meeting("title" => "", "has_agenda" => false)])

      get "/amanuensis/api/upcoming-meetings"

      row = response.parsed_body["meetings"].first
      expect(row["title"]).to eq("")
      expect(row["has_agenda"]).to eq(false)
    end

    it "returns an empty list for an empty calendar" do
      stub_upcoming(meetings: [])

      get "/amanuensis/api/upcoming-meetings"

      expect(response.status).to eq(200)
      expect(response.parsed_body).to eq("meetings" => [])
    end

    it "keeps http and https urls" do
      stub_upcoming(
        meetings: [
          meeting("id" => "s", "url" => "https://app.example.com/m/s"),
          meeting("id" => "p", "url" => "http://app.example.com/m/p"),
        ],
      )

      get "/amanuensis/api/upcoming-meetings"

      expect(response.parsed_body["meetings"].map { |m| m["url"] }).to eq(
        %w[https://app.example.com/m/s http://app.example.com/m/p],
      )
    end

    [
      "javascript:alert(1)",
      "JaVaScRiPt:alert(1)",
      "data:text/html,x",
      "//evil.test/x",
      "/relative/path",
      "not a url",
      "ftp://example.com/x",
      "",
      nil,
    ].each do |bad|
      it "nulls the url #{bad.inspect}" do
        stub_upcoming(meetings: [meeting("url" => bad)])

        get "/amanuensis/api/upcoming-meetings"

        expect(response.parsed_body["meetings"].first["url"]).to be_nil
      end
    end
  end

  describe "#safe_url" do
    it "returns nil instead of raising for a url with invalid encoding" do
      value = "https://a.test/\xFF".dup.force_encoding("UTF-8")

      expect(described_class.new.send(:safe_url, value)).to be_nil
    end
  end

  describe "caching" do
    before do
      sign_in(admin)
      stub_upcoming
    end

    it "makes one upstream request for two calls" do
      2.times { get "/amanuensis/api/upcoming-meetings" }

      expect(WebMock).to have_requested(:get, upstream_url).with(query: { "limit" => "3" }).once
    end

    it "keeps separate entries per limit" do
      stub_upcoming(limit: 7, meetings: [meeting("id" => "seven")])

      get "/amanuensis/api/upcoming-meetings"
      get "/amanuensis/api/upcoming-meetings", params: { limit: 7 }

      expect(response.parsed_body["meetings"].map { |m| m["id"] }).to eq(["seven"])
      expect(WebMock).to have_requested(:get, upstream_url).with(query: { "limit" => "3" }).once
      expect(WebMock).to have_requested(:get, upstream_url).with(query: { "limit" => "7" }).once
    end

    it "does not cache a failure" do
      WebMock.reset!
      stub_request(:get, upstream_url).with(query: { "limit" => "3" }).to_return(
        { status: 500, body: "boom" },
        {
          status: 200,
          headers: {
            "Content-Type" => "application/json",
          },
          body: { meetings: [meeting] }.to_json,
        },
      )

      get "/amanuensis/api/upcoming-meetings"
      expect(response.status).to eq(502)

      get "/amanuensis/api/upcoming-meetings"
      expect(response.status).to eq(200)
      expect(response.parsed_body["meetings"].length).to eq(1)
    end
  end

  describe "failure" do
    before { sign_in(admin) }

    it "answers 502 with an empty list when the API returns 500" do
      stub_request(:get, upstream_url).with(query: { "limit" => "3" }).to_return(
        status: 500,
        body: "boom",
      )

      get "/amanuensis/api/upcoming-meetings"

      expect(response.status).to eq(502)
      expect(response.parsed_body["meetings"]).to eq([])
      expect(response.parsed_body["error"]).to be_present
    end

    it "answers 502 when the API is unreachable" do
      stub_request(:get, upstream_url).with(query: { "limit" => "3" }).to_timeout

      get "/amanuensis/api/upcoming-meetings"

      expect(response.status).to eq(502)
      expect(response.parsed_body["meetings"]).to eq([])
    end

    it "answers 502 when the plugin is not configured" do
      SiteSetting.amanuensis_api_url = ""

      get "/amanuensis/api/upcoming-meetings"

      expect(response.status).to eq(502)
      expect(response.parsed_body["meetings"]).to eq([])
    end
  end
end
