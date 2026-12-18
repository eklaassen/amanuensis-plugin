# frozen_string_literal: true

require_relative "../support/plugin_contract"

# Drives the topic footer button and its dialog in a real browser, against a
# stubbed Amanuensis API that remembers what was saved. CSRF protection is on,
# as in amanuensis_upload_spec.rb, so the writes only pass with a real token.
describe "Amanuensis agenda button" do
  fab!(:user)
  fab!(:group)
  fab!(:topic) { Fabricate(:post).topic }
  fab!(:other_topic) { Fabricate(:post).topic }

  let(:base_url) { "https://amanuensis.example.com/v1/plugin/agenda-candidates" }
  let(:button_id) { "#topic-footer-button-amanuensis-agenda" }
  let(:modal) { ".amanuensis-agenda-modal" }

  around do |example|
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    begin
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = original
    end
  end

  before do
    SiteSetting.amanuensis_enabled = true
    SiteSetting.amanuensis_api_url = "https://amanuensis.example.com"
    SiteSetting.amanuensis_api_secret = "read-secret"
    SiteSetting.amanuensis_admin_key = "admin-secret"
    SiteSetting.amanuensis_writing_group = group.name
    group.add(user)
    @flags = {}
    stub_api
    sign_in(user)
  end

  def json_response(status, body)
    { status: status, headers: { "Content-Type" => "application/json" }, body: body.to_json }
  end

  def flag(note:, by: user.username, status: "pending")
    { "status" => status, "note" => note, "flagged_by_username" => by }
  end

  def topic_id_in(uri)
    uri.path.split("/").last.to_i
  end

  def stub_api
    stub_request(:get, %r{\A#{base_url}/by-topic/\d+\z}).to_return do |request|
      found = @flags[topic_id_in(request.uri)]
      found ? json_response(200, found) : json_response(404, { code: "not_found" })
    end

    stub_request(:post, base_url).to_return do |request|
      body = JSON.parse(request.body)
      saved = flag(note: body["note"], by: body["flagged_by_username"])
      @flags[body["discourse_topic_id"]] = saved
      json_response(201, saved)
    end

    stub_request(:delete, %r{\A#{base_url}/by-topic/\d+\z}).to_return do |request|
      @flags.delete(topic_id_in(request.uri))
      { status: 204, body: "" }
    end
  end

  it "adds a topic with a note, edits the note and removes it" do
    visit topic.url

    expect(page).to have_css(button_id, text: "Add to agenda")
    find(button_id).click
    find("#{modal} textarea").fill_in(with: "Worth twenty minutes")
    within(modal) { click_button("Add to agenda") }

    expect(page).to have_no_css(modal)
    expect(page).to have_css(button_id, text: "Suggested by you")

    find(button_id).click
    expect(page).to have_field("amanuensis-agenda-note", with: "Worth twenty minutes")
    find("#{modal} textarea").fill_in(with: "Ten is enough")
    within(modal) { click_button("Save note") }

    expect(page).to have_no_css(modal)
    expect(@flags.dig(topic.id, "note")).to eq("Ten is enough")

    find(button_id).click
    within(modal) { click_button("Remove") }

    expect(page).to have_no_css(modal)
    expect(page).to have_css(button_id, text: "Add to agenda")
    expect(@flags).to be_empty
  end

  it "shows who suggested a topic, and never carries that over to another topic" do
    @flags[topic.id] = flag(note: "from mira", by: "mira")

    visit topic.url
    expect(page).to have_css(button_id, text: "Suggested by mira")

    page.execute_script(
      "require('discourse/lib/url').default.routeTo(arguments[0])",
      other_topic.relative_url,
    )

    expect(page).to have_css("#topic-title", text: other_topic.title)
    expect(page).to have_css(button_id, text: "Add to agenda")
  end

  it "names nobody for a suggestion that has no forum username" do
    @flags[topic.id] = flag(note: "reopened in the web app", by: nil)

    visit topic.url

    expect(page).to have_css(button_id, text: /\ASuggested\z/)
  end

  it "disables the button for a topic on an agenda" do
    @flags[topic.id] = flag(note: nil, status: "scheduled")

    visit topic.url

    expect(page).to have_css("#{button_id}[disabled]", text: "On an agenda")
  end

  it "keeps the dialog and the typed note when saving fails" do
    stub_request(:post, base_url).to_return(json_response(500, {}))

    visit topic.url
    find(button_id).click
    find("#{modal} textarea").fill_in(with: "Do not lose this")
    within(modal) { click_button("Add to agenda") }

    expect(page).to have_css(modal, text: "Could not reach Amanuensis")
    expect(page).to have_field("amanuensis-agenda-note", with: "Do not lose this")
  end

  it "shows no button when the state cannot be read" do
    stub_request(:get, "#{base_url}/by-topic/#{topic.id}").to_return(json_response(500, {}))

    visit topic.url

    expect(page).to have_css("#topic-footer-buttons")
    expect(page).to have_no_css(button_id)
  end

  it "shows no button to someone who cannot write" do
    group.remove(user)

    visit topic.url

    expect(page).to have_css("#topic-footer-buttons")
    expect(page).to have_no_css(button_id)
  end
end
