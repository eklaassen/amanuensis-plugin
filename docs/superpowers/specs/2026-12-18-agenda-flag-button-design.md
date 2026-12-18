# Agenda button on forum topics

Issue: eklaassen/amanuensis-plugin#37. Approved in brainstorm on 2026-12-18.

## Objective

A writer can put the forum topic they are reading on the list of agenda candidates, add or edit a note, and take it off again. Agendas are built in the amanuens.is web app, so this is the plugin's only agenda feature.

## Prerequisite: one new route in `amanuensis`

The plugin cannot read whether a topic is already listed, because the only plugin read route was removed in `amanuensis#726`. A separate PR in `eklaassen/amanuensis`, with its own `docs/prs/` spec, adds:

`GET /v1/plugin/agenda-candidates/by-topic/:discourse_topic_id`

- Credential: `requirePluginCredential('read_write')`, the same as the existing POST and DELETE.
- 200: `{ "status": "pending" | "scheduled" | "discussed", "agenda_id": string | null, "note": string | null, "flagged_by_username": string | null }`. The username is null once someone reopens a discussed topic in the web app.
- 404: `AppError.notFound('Agenda candidate not found')` when the credential's project has no record for the topic.
- Contract entry in `src/routes/v1/plugin/contract.ts` and regenerated `contract/plugin-api.v1.json`, plus tests and the update to `docs/architecture/agenda-candidate-bucket.md`.
- POST and DELETE do not change. No migration.

**Merge and deploy it before this plugin change ships.** A server without the route answers 404, which the plugin reads as "not listed", and saving would then replace an existing note. Once the server PR merges, the plugin's `contract-drift` CI job fails on every plugin PR until the fixture is re-vendored (Task 1).

The forum must also be connected to the amanuensis project with a matching base URL, or saving fails with 400 `foreign_origin`.

## Settled decisions

| Question | Decision |
| --- | --- |
| Who | `Amanuensis::Permissions.writer?` (staff or the writing group). Any writer can edit or remove a pending suggestion, and the button shows who made it. |
| Which topics | Any non-PM topic the writer can see, including restricted categories and closed or archived topics. |
| On an agenda | The button is disabled. Removal happens in the web app only. |
| State storage | No topic custom field. Read from the API when a writer opens a topic, cached 60 seconds. |
| Unreadable state | No button. |
| Save or remove fails | The dialog stays open with the error and keeps the typed note. |
| Rate limit | 20 saves and removals combined per user per hour. Discourse exempts staff by default. |

### States

| State | Button | Click |
| --- | --- | --- |
| No record, or `discussed` | "Add to agenda" | Dialog with an empty note |
| `pending` | "Suggested by {username}", "Suggested by you", or "Suggested" when there is no username | Dialog with the note filled in, save and remove |
| `scheduled` | "On an agenda", disabled | Nothing |
| Cannot be read, not a writer, PM, plugin disabled | None | |

## Architecture

```
Browser (writer)                         Discourse (Rails)                              Amanuensis API
service:amanuensis-agenda-flag   GET    /amanuensis/api/topics/:id/agenda-flag  -->  GET    /v1/plugin/agenda-candidates/by-topic/:id
  ^ page:topic-loaded            POST   (same path)                             -->  POST   /v1/plugin/agenda-candidates
  |                              DELETE (same path)                             -->  GET by-topic, then DELETE by-topic
topic footer button -> AmanuensisAgendaModal                                         (all with the admin key)
```

The browser sends only the note. Discourse supplies the topic id, title, URL, user id and username.

### Plugin server contract

All three actions require login, then `ensure_writer`, then load the topic: missing topic 404, `guardian.ensure_can_see!` (403), private message 403. These run before any cache read or upstream call.

Success body for all three: `{ "state": "none" | "pending" | "scheduled", "note": string | null, "flagged_by_username": string | null }`. `discussed` and no record both serialize as `none` with null fields.

- **GET** reads `Rails.cache` (`amanuensis:agenda-flag:v1:<topic_id>`, 60 seconds). Upstream 404 is `none`. Any other failure is 502 and is not cached.
- **POST** `{ note }`. Always sends `note` upstream, `nil` when blank, because an omitted note erases the saved one. If upstream answers `already_scheduled`, respond 409.
- **DELETE** reads the state upstream, never from the cache. `scheduled` responds 409 and no upstream DELETE is sent. Upstream 404 on the DELETE counts as removed. A topic scheduled between the check and the delete is removed from a draft agenda; that race is accepted.
- **409 and 502 bodies:** `{ "errors": ["<message>"] }`. Upstream status is logged with `Rails.logger.warn`.
- After a successful POST or DELETE, and after a 409, delete the topic's cache key.
- POST and DELETE share `RateLimiter.new(current_user, "amanuensis-agenda-flag", 20, 1.hour).performed!`.

### Client behavior

- The service loads on the `page:topic-loaded` app event, only for writers and non-PM topics. State is kept per topic id, so one topic never shows another's. A state that has not loaded renders no button.
- The footer button has priority 1, which puts it last in the row, before Reply. `dropdown()` returns `this.site.mobileView`, like core's Flag and Defer, so on phones it sits in the overflow sheet where its label is visible.
- The label has a maximum width of 240px and ends in an ellipsis. The title and aria-label hold the full text.
- The dialog shows the topic title, "Suggested by {username}" when pending, and a note field (optional, 2000 characters). On a topic in a restricted category it adds "The title and note are visible to anyone who can see the agenda."
- After a successful save or remove the dialog closes and the button label changes. No toast.
- On 409 the dialog stays open with the message, its save and remove buttons are disabled, and the footer button becomes "On an agenda".

## Files

| File | Change |
| --- | --- |
| `app/controllers/amanuensis/agenda_flags_api_controller.rb` | new |
| `config/routes.rb` | three routes |
| `assets/javascripts/discourse/services/amanuensis-agenda-flag.js` | new |
| `assets/javascripts/discourse/components/amanuensis-agenda-modal.gjs` | new |
| `assets/javascripts/discourse/api-initializers/amanuensis-agenda-button.js` | new |
| `assets/stylesheets/amanuensis.scss` | truncation and dialog styles |
| `config/locales/client.en.yml`, `server.en.yml`, `plugin.rb` | strings and icons |
| `spec/fixtures/plugin-api.v1.json` | re-vendored |
| `spec/requests/amanuensis/agenda_flags_api_controller_spec.rb`, `spec/system/amanuensis_agenda_flag_spec.rb` | new |
| `docs/next-steps/agenda-candidate-bucket.md`, `docs/next-steps/README.md`, `README.md`, `DESIGN.md` | remove stale doc, document the button |

## Seams & Interfaces

Reuse (verified in this repo at `c6f7275` and Discourse core at `768a4ed1`):

- `Amanuensis::ApiClient.admin` with `get(path, params)`, `post(path, body)`, `delete(path, params)`, returning `Result(status, body, error)` with `ok?`. Pass the POST body with braces.
- `Amanuensis::ApiController` (`requires_login`, CSRF protection, `ensure_writer`).
- `current_user.can_write_amanuensis` and the `amanuensis_enabled` client site setting. No new serializer flag.
- `spec/support/plugin_contract.rb`: `Amanuensis::PluginContractFixture.credential_for` and `.schema_violations`.
- `Topic#url`, `Topic#private_message?`, `guardian.ensure_can_see!`, `RateLimiter`.
- `api.registerTopicFooterButton` (`discourse/lib/register-topic-footer-button`), `api.onAppEvent("page:topic-loaded", fn)`, `service:modal`, `DModal`, `DModalCancel`, `DButton`, `DCharCounter` (`discourse/ui-kit/`), `extractError` (`discourse/lib/ajax-error`).

New signatures:

```ruby
# app/controllers/amanuensis/agenda_flags_api_controller.rb
class Amanuensis::AgendaFlagsApiController < Amanuensis::ApiController
  def show    # GET    /amanuensis/api/topics/:topic_id/agenda-flag
  def create  # POST   /amanuensis/api/topics/:topic_id/agenda-flag
  def destroy # DELETE /amanuensis/api/topics/:topic_id/agenda-flag
end
```

```js
// service:amanuensis-agenda-flag
load(topic)           // Promise<void>, quiet on failure
stateFor(topicId)     // { state, note, flaggedByUsername } | undefined
save(topicId, note)   // Promise<void>, rejects with the ajax error
remove(topicId)       // Promise<void>, rejects with the ajax error
markScheduled(topicId)

// <AmanuensisAgendaModal @model={{hash topic=topic}} @closeModal={{...}} />
```

## Build Order

### Task 1: Server endpoints (TDD)

- **Files:** controller, `config/routes.rb` (`topic_id: /\d+/`), `config/locales/server.en.yml`, `spec/fixtures/plugin-api.v1.json`, request spec.
- **Consumes:** the `amanuensis` route. Copy its `contract/plugin-api.v1.json` over the fixture first. It can come from the open PR branch, but `contract-drift` passes only after that PR merges.
- **Produces:** the plugin server contract above. Also update the `amanuensis_admin_key` setting description to mention agenda suggestions.
- **Tests:** anonymous, non-writer, writer without access to a restricted category, PM and missing topic, with a warm cache; credential and body checked against the fixture; `note: nil` sent for a blank note; `discussed` and 404 become `none`; 502 is not cached; cache cleared after POST and DELETE; DELETE on `scheduled` with a cached `pending` gives 409 and sends no DELETE; `already_scheduled` gives 409; the 21st write by a non-staff writer is limited.

### Task 2: Icons, locales and styles

- **Files:** `plugin.rb` (`register_svg_icon` for `calendar-plus` and `calendar-check`; `calendar-days` exists), `client.en.yml` under `js.amanuensis.agenda`, `amanuensis.scss`.
- **Strings:** button "Add to agenda", "Suggested by %{username}", "Suggested by you", "On an agenda". Dialog titles "Add to agenda" (new) and "Agenda suggestion" (pending). "Note (optional)", placeholder "Why is this worth discussing?", "Add to agenda", "Save note", "Saving…", "Remove", "Cancel", and the visibility sentence above.
- **Styles:** `.amanuensis-agenda-button` gets `max-width: 240px` in the desktop row and a truncating `.d-button-label` (`min-width: 0`, `overflow: hidden`, `text-overflow: ellipsis`, `white-space: nowrap`). In the phone sheet the label truncates at the sheet width, and the sheet must not grow wider than the screen. Long usernames in the dialog wrap (`overflow-wrap: anywhere`).

### Task 3: Service

- **Files:** `services/amanuensis-agenda-flag.js`.
- **Consumes:** Task 1 routes. **Produces:** the service signatures above.
- One in-flight request per topic id; a failed read leaves the topic's state undefined.

### Task 4: Dialog

- **Files:** `components/amanuensis-agenda-modal.gjs`.
- **Consumes:** the service, Task 2 strings.
- Remove uses `btn-danger`. Buttons are disabled while a request is in flight. Errors show through the modal's flash. On 409, call `markScheduled` and keep save and remove disabled.

### Task 5: Footer button and system spec

- **Files:** `api-initializers/amanuensis-agenda-button.js`, `spec/system/amanuensis_agenda_flag_spec.rb`.
- **Consumes:** Tasks 3 and 4. Returns early when the plugin is disabled or the user is not a writer.
- **Tests:** as a writer with a stubbed API, add with a note, reopen and edit it, remove it; a scheduled topic shows a disabled button; a failed save keeps the dialog and note; a non-writer sees no button. Run with CSRF protection on, as `amanuensis_upload_spec.rb` does.

### Task 6: Docs and checks

- Delete `docs/next-steps/agenda-candidate-bucket.md` (it describes 409s on flag, a read credential and a plugin agenda builder, none of which exist) and its row and paragraph in `docs/next-steps/README.md`.
- Add the button to `README.md` and the dialog to the `DESIGN.md` component table.
- **Verify:** `bundle exec stree check`, `bundle exec rubocop`, `pnpm lint`. RSpec runs in CI.
- **Manual check** on a real forum, recorded in the PR: desktop and 360px width, light and dark, a long username, and a non-writer account.
- Rename the branch to `feat/...` and open the PR against `develop` with a conventional-commit title and no attribution lines.

## Review Focus

1. **Access before cache and upstream.** A writer who cannot see the topic gets 403 even when another writer warmed the cache (Task 1).
2. **Stale cache on remove.** A topic cached as `pending` but now `scheduled` must not be deleted (Task 1).
3. **Note erasure.** Every POST carries a `note` key, and editing starts from the saved note (Tasks 1 and 5).
4. **Failed reads.** A 502 is never cached and never renders as "Add to agenda" (Tasks 1 and 5).
5. **Topic switching.** Moving from a listed topic to an unlisted one never shows the previous topic's state (Task 5).

## Design Reference

- **Deck:** Agenda button and dialog (`agenda-flag-button`)
- **Retention:** Prune on PR merge
- **Brief:** `docs/superpowers/specs/2026-12-18-agenda-flag-button-design.md`

The deck is a single untracked HTML file under `tmp/design-canvas/agenda-flag-button/`. It does not travel with the branch, so this block carries the decisions. Delete it and `.claude/launch.json` after the PR merges.

### Artboards

| Board ID | Title | Size |
| --- | --- | --- |
| `topic-desktop` | Topic, interactive | 960 × 560 |
| `states-desktop` | Every button state | 960 × 580 |
| `topic-phone` | Topic, interactive | 360 × 700 |
| `menu-new` | Sheet: not listed | 360 × 700 |
| `menu-listed` | Sheet: suggested | 360 × 700 |
| `menu-scheduled` | Sheet: on an agenda | 360 × 700 |
| `dialog-add` | Add | 640 × 520 |
| `dialog-edit` | Edit or remove | 640 × 520 |
| `dialog-saving` | Saving | 640 × 520 |
| `dialog-error` | Save failed | 640 × 520 |
| `dialog-limit` | Rate limited | 640 × 520 |
| `dialog-conflict` | Scheduled meanwhile | 640 × 520 |
| `saved` | Saved | 640 × 520 |
| `dialog-readonly` | Read-only (not chosen) | 640 × 520 |
| `dialog-add-phone` | Add, phone | 360 × 700 |
| `dialog-edit-phone` | Edit, phone | 360 × 700 |
| `edit-light` | Edit, light | 640 × 520 |
| `edit-dark` | Edit, dark | 640 × 520 |

### Settled Decisions

- The button is last in the footer row, before Reply. On phones it is in the overflow sheet.
- Wording is "Add to agenda". The word "flag" is not used in the UI, because Discourse's Flag button reports posts to moderators.
- A topic on an agenda shows a disabled "On an agenda" button. There is no read-only dialog.
- Remove is a red button.
- The button is at most 240px wide and truncates with an ellipsis.
- The visibility sentence shows on restricted topics only.
- Saving changes the button label, with no toast.

### Kit Gaps

- Truncating footer button style (Task 2).
- Agenda dialog component (Task 4).
- `calendar-plus` and `calendar-check` icons (Task 2).

### Differences

- The mockup copies Discourse's styling by eye. Production uses core components and the forum theme.
- The rate limit message is Discourse's own, not the mockup's sentence.
- The character counter is `DCharCounter`, which reads "0/2000".
- When this is the only overflow button on a phone, core shows it in the footer as an icon without a label.

### Open Review Comments

- None.
