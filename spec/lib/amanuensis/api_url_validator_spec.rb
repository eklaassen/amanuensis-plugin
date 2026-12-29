# frozen_string_literal: true

require "rails_helper"

RSpec.describe Amanuensis::ApiUrlValidator do
  def save(url)
    SiteSetting.amanuensis_api_url = url
  end

  it "lets the setting be saved with an https URL" do
    save("https://amanuensis.example.com")

    expect(SiteSetting.amanuensis_api_url).to eq("https://amanuensis.example.com")
  end

  it "lets the setting be cleared" do
    save("https://amanuensis.example.com")
    save("")

    expect(SiteSetting.amanuensis_api_url).to eq("")
  end

  {
    "plain http" => "http://amanuensis.example.com",
    "http on localhost outside development" => "http://localhost:3000",
    "another scheme" => "ftp://amanuensis.example.com",
    "no scheme" => "amanuensis.example.com",
    "no host" => "https://",
    "an unparseable URL" => "https://amanuensis example.com",
    "a malformed address in another scheme" => "mailto:amanuensis",
  }.each do |description, url|
    it "refuses to save #{description}, saying what is expected" do
      expect { save(url) }.to raise_error(Discourse::InvalidParameters, /https/)
      expect(SiteSetting.amanuensis_api_url).to eq("")
    end
  end

  context "when in development" do
    before { Rails.env.stubs(:development?).returns(true) }

    it "allows http on localhost" do
      expect(described_class.new.valid_value?("http://localhost:3000")).to eq(true)
    end

    it "still refuses http on any other host" do
      expect(described_class.new.valid_value?("http://amanuensis.example.com")).to eq(false)
    end
  end
end
