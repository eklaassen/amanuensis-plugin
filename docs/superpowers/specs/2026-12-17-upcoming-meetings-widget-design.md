# Upcoming meetings widget

**Status:** draft for owner review (2026-12-17). No code written, no branch cut, nothing pushed.
**Repo:** `eklaassen/amanuensis-plugin`. PRs base on `develop`.
**Depends on:** API route `GET /v1/plugin/upcoming-meetings?limit=` (amanuensis#730, merged) and the vendored contract (plugin PR #51, merged).

## Objective

Show Writers' Room members what is coming up without leaving the forum. Two surfaces, one fetch:

1. A **card** at the top of the discovery pages (Latest, New, and so on) listing the next 3 meetings.
2. One **sidebar link** in the Amanuensis section that reads "Next meeting · in 2 days" (or "Meeting now") and opens that meeting in the Amanuensis app.

**Success looks like:** a viewer opens the forum and sees the next meetings, each with its time in their own timezone and whether an agenda is published. A non-viewer sees nothing and makes no request. If the API is down, the forum looks exactly as it does today.

**Out of scope:** any API-repo change, agenda contents, a panel on the meetings page, a JS test harness, a user-facing setting for the count.

## Settled decisions (owner-approved in the brainstorm)

- **Placement:** discovery top card (`limit=3`) plus one sidebar link, sharing one fetch.
- **Access:** viewers only (`Amanuensis::Permissions.viewer?`). Non-viewers get no card, no link, no request. The endpoint answers 403 to them.
- **Server proxy with cache:** the plugin proxies the API with the reader credential and caches successful replies in `Rails.cache` for 60 seconds.
- **Time:** the viewer's timezone, plus a relative line ("in 2 days") or "Happening now". Computed from `starts_at` and `ends_at`, no ticking timer.
- **States:** loading is a fixed-height skeleton. Empty keeps the card with "No upcoming meetings". Error hides the card and the link, logs to the console, shows no banner.
- **Rows:** linked title plus an agenda chip. Details under Client below.
- **Sidebar link:** relative time, opens the meeting.

## Architecture

```
Browser (viewer)                         Discourse (Rails)                         Amanuensis API
service:amanuensis-upcoming-meetings --> GET /amanuensis/api/upcoming-meetings --> GET /v1/plugin/upcoming-meetings?limit=N
   |  (one fetch, 60s freshness)           UpcomingMeetingsApiController#index        (reader credential)
   |                                        ensure_viewer -> cache read -> upstream
   +--> discovery-list-container-top connector -> <AmanuensisUpcomingCard>
   +--> sidebar link (reads the same service)
```

### Server contract

`GET /amanuensis/api/upcoming-meetings?limit=<int>`

- Requires login. `ensure_viewer` runs first (403 for anonymous and non-viewers).
- `limit`: blank or non-numeric means 3. A number is clamped into 1..20. The controller always sends the API a valid integer, so the API's own 400 never reaches the browser.
- 200: `{ "meetings": [ { id, title, starts_at, ends_at, time_zone, status, has_agenda, url } ] }`. Exactly those 8 keys per row, in API order (soonest first). `url` is kept only when it parses as an `http` or `https` URL, otherwise `nil`.
- 502: `{ "meetings": [], "error": "<message>" }`. Used for upstream failure, an unparseable reply, and "not configured". Same shape as `MeetingsApiController`.
- Cache: `Rails.cache`, key `amanuensis:upcoming-meetings:v1:<limit>`, `expires_in: 60.seconds`. Stores the already-serialized list. Only `ok?` results are written. The viewer check runs before the cache read.

Upstream fields the plugin knows about (from the API route and PR-85 spec): `id`, `title` (may be `""`), `starts_at`, `ends_at`, `time_zone`, `status` (`scheduled` or `cancelled`), `has_agenda` (true only for a published agenda), `url` (`${WEB_BASE_URL}/projects/:pid/meetings/:id`, or `null`). Rows match the app's Upcoming tab, so in-progress and cancelled meetings appear.

### Client behavior

**Service** `amanuensis-upcoming-meetings` (tracked state: `status` is `idle`, `loading`, `ready` or `error`; `meetings`):

- `load()` is a no-op when the plugin is disabled or `currentUser.can_view_amanuensis` is false.
- While a request is in flight, `load()` returns the same promise (no duplicate requests).
- It refetches only when the data is older than 60 seconds or the status is `error`.
- On failure it sets `error`, logs once to the console, and shows nothing.

**Card** (`discovery-list-container-top` outlet, under the nav pills and above the topic list):

- Header "Upcoming meetings", list of rows, `limit=3`.
- **Row** (grid: time column, title, chips): time as "Thu, Dec 17 · 7:00 PM" in the viewer's zone with a relative line below ("in 2 days") or "Happening now" (a blue "Now" badge when `starts_at <= now < ends_at`).
- Title links to `url` in a new tab with `rel="noopener noreferrer"`. With no `url` it is plain text. A 2-line clamp handles long titles. An empty title shows "Untitled meeting".
- Chip: "Agenda" when `has_agenda`, else an outlined "No agenda yet".
- Cancelled rows: struck-through title, a "Cancelled" badge, no agenda chip.
- Loading: fixed-height skeleton. Empty: card stays, muted line "No upcoming meetings". Error: nothing rendered.

**Sidebar link** (first in the Amanuensis section):

- Text: "Next meeting · in 2 days" or "Meeting now". Tooltip: title plus full time. Opens the next meeting's `url`.
- "Next" is the first meeting that is not cancelled (a small assumption beyond the approved design: a cancelled meeting is never "next"). In progress means `starts_at <= now < ends_at`.
- Omitted when there is no next meeting, the service is in error, or the next meeting has no `url`.
- **Unverified:** whether a section link can read a service reactively, offer a `hidden` state, and open an external URL. Task 5 starts by proving this against Discourse core. **Fallback if it cannot:** a static link titled "Upcoming meetings" that goes to `/amanuensis/meetings`.

## Files

| File | Change |
| --- | --- |
| `config/routes.rb` | add `get "/upcoming-meetings" => "upcoming_meetings_api#index"` in the `scope "/api"` block |
| `app/controllers/amanuensis/upcoming_meetings_api_controller.rb` | new |
| `spec/requests/amanuensis/upcoming_meetings_api_controller_spec.rb` | new |
| `plugin.rb` | `register_svg_icon` for the sidebar calendar icon and the external-link icon |
| `assets/javascripts/discourse/services/amanuensis-upcoming-meetings.js` | new |
| `assets/javascripts/discourse/components/amanuensis-upcoming-card.gjs` | new (card, skeleton, empty) |
| `assets/javascripts/discourse/components/amanuensis-upcoming-row.gjs` | new |
| `assets/javascripts/discourse/components/amanuensis-local-time.gjs` | optional `@format`; default unchanged |
| `assets/javascripts/discourse/connectors/discovery-list-container-top/amanuensis-upcoming.gjs` | new connector (the directory does not exist yet) |
| `assets/javascripts/discourse/api-initializers/amanuensis-sidebar.js` | add the link |
| `assets/stylesheets/amanuensis.scss` | card, row, skeleton, badge variants, sidebar link |
| `config/locales/client.en.yml` | new keys under `js.amanuensis.upcoming` and `js.amanuensis.sidebar` |
| `DESIGN.md` | add the new components to the component table (committed with this spec, extended in the last task) |
| `README.md` | one paragraph on the widget and its endpoint |

## Seams & Interfaces

**Verified existing (read directly in this worktree):**

- `Amanuensis::ApiController < ::ApplicationController` (`app/controllers/amanuensis/api_controller.rb`): `requires_login`, `requires_plugin`, private `ensure_viewer` raising `Discourse::InvalidAccess` (403 for JSON).
- `Amanuensis::ApiClient.reader.get(path, params = {})` returns `Result(status, body, error)`; `Result#ok?` is true for no error and a 2xx status. Returns a not-configured result (not an exception) when the URL or secret is blank (`lib/amanuensis/api_client.rb`).
- `Amanuensis::Permissions.viewer?(user)` (`lib/amanuensis/permissions.rb`): false for nil, true for staff, writers, and the viewing group.
- `MeetingsApiController#index` is the pattern for the 502 shape.
- `config/routes.rb`: API routes live in `scope "/api", defaults: { format: :json }` inside `Amanuensis::Engine.routes.draw`.
- `plugin.rb`: `register_svg_icon "<name>" if respond_to?(:register_svg_icon)`; `add_to_serializer(:current_user, :can_view_amanuensis)`.
- `assets/javascripts/discourse/api-initializers/amanuensis-sidebar.js`: gates on `amanuensis_enabled` and `currentUser.can_view_amanuensis`, builds links with `buildLink(BaseCustomSidebarSectionLink, { name, href, title, icon })` (getters `name`, `href`, `title`, `text`, `prefixType`, `prefixValue`).
- `AmanuensisLocalTime` (`@timestamp`, `@relative`; renders in `currentUser.user_option.timezone` with a `guess()` fallback; default format `"MMMM D, YYYY h:mm A"`).
- `AmanuensisBadge` (`@variant`, `@label`) renders `amanuensis-badge amanuensis-badge-<variant>`. `AmanuensisEmpty` and `AmanuensisError` take `@message`.
- `spec/support/plugin_contract.rb`: `Amanuensis::PluginContractFixture.credential_for(method:, path:)` returns `:reader` or `:admin`. `spec/fixtures/plugin-api.v1.json` already lists `GET /v1/plugin/upcoming-meetings` with credential `pluginSecret`.
- Request-spec setup pattern: `fab!(:user)`, `fab!(:admin)`, `fab!(:group)`, SiteSetting block, WebMock stubs on `https://amanuensis.example.com/v1/plugin/...` (`spec/requests/amanuensis/meetings_api_controller_spec.rb`).
- `pnpm lint` runs stylelint, prettier and eslint (`package.json`).

**Introduced:**

```ruby
# app/controllers/amanuensis/upcoming_meetings_api_controller.rb
class Amanuensis::UpcomingMeetingsApiController < Amanuensis::ApiController
  DEFAULT_LIMIT = 3
  MAX_LIMIT = 20
  CACHE_TTL = 60.seconds
  FIELDS = %w[id title starts_at ends_at time_zone status has_agenda url].freeze
  before_action :ensure_viewer
  def index; end # renders { meetings: [...] } or 502 { meetings: [], error: }

  private

  def limit_param; end         # => Integer in 1..20 (default 3)
  def cache_key(limit); end    # => "amanuensis:upcoming-meetings:v1:#{limit}"
  def serialize_meeting(row); end # => Hash with exactly FIELDS, url passed through safe_url
  def safe_url(value); end     # => String (http/https only) or nil
end
```

```js
// services/amanuensis-upcoming-meetings.js
export default class AmanuensisUpcomingMeetingsService extends Service {
  @tracked status;   // "idle" | "loading" | "ready" | "error"
  @tracked meetings; // [{ id, title, starts_at, ends_at, time_zone, status, has_agenda, url }]
  load(): Promise<void>
  get next(): meeting | undefined  // first non-cancelled meeting, else undefined
}
// components: <AmanuensisUpcomingCard /> (reads the service), <AmanuensisUpcomingRow @meeting={{...}} />
// AmanuensisLocalTime gains an optional @format (moment format string)
```

**Kit Gaps** (each owned by Task 2, which precedes every consumer): the badge variants `agenda`, `no-agenda`, `cancelled`, `now`; the external-link icon; the sidebar calendar icon; the skeleton and card/row styles.

## Build Order

### Task 1: Server endpoint (TDD)

- **Files:** `config/routes.rb`, `upcoming_meetings_api_controller.rb`, `upcoming_meetings_api_controller_spec.rb`.
- **Produces:** `GET /amanuensis/api/upcoming-meetings`.
- **Consumes:** `ApiController#ensure_viewer`, `ApiClient.reader.get`, `PluginContractFixture.credential_for`.
- Write the request spec first (failing), then the controller. The spec covers:
  - access: anonymous 403, signed-in non-viewer 403, viewing-group member 200, staff 200
  - the reader credential: assert `credential_for(method: :get, path: "/v1/plugin/upcoming-meetings") == :reader` and that the stub matches the `Authorization: Bearer test-secret` header
  - `limit`: absent, `""`, `"abc"` send 3; `"0"` and `"-5"` send 1; `"99"` sends 20; `"7"` sends 7
  - serialization: extra upstream keys are dropped; the 8 keys come back in API order
  - `url`: `https://...` and `http://...` pass; `javascript:alert(1)`, `data:text/html,x`, `//evil.test/x`, `"not a url"`, `""`, `nil` become `nil`
  - cache (swap in an `ActiveSupport::Cache::MemoryStore` for `Rails.cache`): two calls make one upstream request; `limit=3` and `limit=7` use separate keys
  - failure: upstream 500, a transport error, and "not configured" (blank `amanuensis_api_url`) all give 502 with `{meetings: [], error:}`
- **Verify:** `bundle exec rspec spec/requests/amanuensis/upcoming_meetings_api_controller_spec.rb`. **This does not run locally** (`script/test-local` fails: container Ruby 4.0.10 against Discourse core `~> 3.4`). CI is the only place RSpec runs, and the PR test plan must say so.

### Task 2: Kit gaps, locales and styles

- **Files:** `plugin.rb`, `config/locales/client.en.yml`, `assets/stylesheets/amanuensis.scss`.
- **Produces:** icons `calendar-days` and `up-right-from-square` registered; locale keys (`amanuensis.upcoming.title`, `.empty`, `.untitled`, `.agenda`, `.no_agenda`, `.cancelled`, `.now`, `.happening_now`, `.opens_in_new_tab`; `amanuensis.sidebar.next_meeting`, `.meeting_now`); styles for `.amanuensis-upcoming` (and `-header`, `-list`, `-row`, `-when`, `-title`, `-chips`, `-empty`, `-skel`), badge variants, and the sidebar link.
- Row grid: `200px 1fr auto`, collapsing to one column at the existing `@media (width <= 600px)` breakpoint. Radii 10px (card) and 20px (pills), per `DESIGN.md`.
- Use `surface-fg` for small text, never `muted-fg` (it fails 4.5:1 in the light theme; see `DESIGN.md` > Known gaps). "No agenda yet" is an outlined chip for the same reason.
- Keep the Discourse variable chain: `var(--d-content-X, var(--<discourse-var>, var(--amanuensis-token)))`.
- **Verify:** `pnpm lint`.

### Task 3: Service and local-time format

- **Files:** `services/amanuensis-upcoming-meetings.js`, `amanuensis-local-time.gjs`.
- **Consumes:** `ajax` from `discourse/lib/ajax`; `service:currentUser`, `service:site-settings`.
- **Produces:** the service above; `AmanuensisLocalTime @format`.
- Behavior as in "Client behavior > Service". `load()` requests `/amanuensis/api/upcoming-meetings?limit=3`.
- **Verify:** `pnpm lint`, plus the manual check in Task 6 (there is no JS test harness).

### Task 4: Card, row and connector

- **Files:** `amanuensis-upcoming-card.gjs`, `amanuensis-upcoming-row.gjs`, `connectors/discovery-list-container-top/amanuensis-upcoming.gjs`.
- **Consumes:** the service, `AmanuensisLocalTime`, `AmanuensisBadge`, `AmanuensisIcon` or `d-icon`, the styles from Task 2.
- The connector renders the card only when `currentUser.can_view_amanuensis` and the plugin is enabled, and calls `load()` once on render.
- Row: relative text from `moment` (`from now`) with "Happening now" when `starts_at <= now < ends_at`. A cancelled row never shows "Now".
- **Verify:** `pnpm lint`.

### Task 5: Sidebar link

- **Files:** `amanuensis-sidebar.js`.
- **Consumes:** the service (`next`).
- **First step (spike, ~15 min):** confirm in a running Discourse that a section link class can read tracked service state, can hide itself, and that an external `href` navigates. Look at `frontend/discourse/app/lib/sidebar/base-custom-sidebar-section-link.js` in Discourse core. If any of the three fails, switch to the fallback link in "Sidebar link" and record the result in the PR description.
- **Verify:** `pnpm lint` and the manual check.

### Task 6: Docs, DESIGN.md and final checks

- **Files:** `README.md`, `DESIGN.md`.
- Add the paragraph to the README. Add `AmanuensisUpcomingCard`, `AmanuensisUpcomingRow` and the new badge variants to the `DESIGN.md` component table.
- **Manual check** (no JS test harness exists), recorded in the PR: viewer sees the card and link; non-viewer sees neither and the network tab shows no request to `/amanuensis/api/upcoming-meetings`; API down hides both; empty calendar shows "No upcoming meetings"; light and dark themes; a 360px-wide viewport.
- **Verify:** `pnpm lint`. Open the PR against `develop` with a conventional-commit title (for example `feat: upcoming meetings card and sidebar link`), no AI attribution, and a test plan that says RSpec runs only in CI.
- After the PR merges, delete `tmp/design-canvas/upcoming-meetings/` (untracked, so there is no removal task in the PR) and `.claude/launch.json`.

## Review Focus

Each item is pinned by the named test.

1. **Access before cache.** A cache warmed by staff must not serve an anonymous or non-viewer request. Test (Task 1): warm the cache as staff, then assert 403 for anonymous and non-viewer, with no extra upstream call.
2. **Errors are never cached.** Test (Task 1): upstream 500 gives 502, the next request with a healthy upstream gives 200 with data (so the 502 left nothing in the cache).
3. **`url` scheme filtering.** A `javascript:`, `data:` or relative `url` must not reach the browser. Test (Task 1): the table of values above.
4. **`limit` clamp and cache-key isolation.** Hostile or odd `limit` values never reach the API, and `limit=3` never answers `limit=7`. Test (Task 1).
5. **Only whitelisted fields leave the server.** An upstream row with extra keys (for example attendees, agenda text) comes back with exactly the 8 fields. Test (Task 1).

Client behavior (no request for non-viewers, in-flight de-duplication, 60-second freshness) has no automated test because the repo has no JS harness; it is covered by the manual check in Task 6. This is a known gap, not a claim of coverage.

## Testing and acceptance

- Request spec as in Task 1 (CI only).
- `pnpm lint` passes.
- Manual check from Task 6 done and recorded.
- Acceptance: the card shows the next 3 meetings with the right time, chip and link for each; the sidebar link shows the next meeting; non-viewers and API failures leave the forum unchanged.

## Design Reference

- **Deck:** Upcoming meetings widget (`upcoming-meetings`)
- **Retention:** Prune on PR merge
- **Brief:** `docs/superpowers/specs/2026-12-17-upcoming-meetings-widget-design.md`

The deck is Tier 3 (a single HTML file under `tmp/design-canvas/upcoming-meetings/`, served on localhost). It is untracked and gitignored, so it does not travel with the branch. This block carries the decisions.

### Artboards

| Board ID | Title | Size |
| --- | --- | --- |
| `card-desktop` | Card, desktop (with state control) | 960 × 560 |
| `card-phone` | Card, phone | 360 × 760 |
| `card-variants-desktop` | Variants, desktop | 960 × 560 |
| `card-variants-phone` | Variants, phone | 360 × 760 |
| `card-loading` | Loading | 960 × 540 |
| `card-empty` | Empty | 960 × 410 |
| `card-error-hidden` | Error (card hidden) | 960 × 330 |
| `sidebar-next` | Sidebar, next meeting | 280 × 300 |
| `sidebar-now` | Sidebar, in progress | 280 × 300 |
| `sidebar-none` | Sidebar, link omitted | 280 × 300 |
| `card-light` | Card, pinned light | 640 × 560 |
| `card-dark` | Card, pinned dark | 640 × 560 |

### Settled Decisions

- The card sits in `discovery-list-container-top`, under the nav pills and above the topic list. It shows 3 rows.
- Row layout is a 3-column grid (time, title, chips), one column at phone width.
- Time shows the viewer's zone, plus a relative line or "Happening now". An in-progress row also gets a blue "Now" badge.
- Titles link to the meeting in a new tab with an external-link icon. A missing `url` gives a plain title. Titles clamp at 2 lines. An empty title reads "Untitled meeting".
- "Agenda" chip when published, an outlined "No agenda yet" chip otherwise. Cancelled rows show a "Cancelled" badge, a struck-through title and no agenda chip.
- Loading is a fixed-height skeleton. Empty keeps the card with "No upcoming meetings". Error hides the card and the link.
- The sidebar link is first in the Amanuensis section and reads "Next meeting · in 2 days" or "Meeting now". It is omitted when empty, in error or without a `url`.
- Small text uses `surface-fg`, not `muted-fg`, because of the measured contrast failures in `DESIGN.md`.

### Kit Gaps

- Badge variants `agenda`, `no-agenda`, `cancelled`, `now` (Task 2).
- External-link icon, registered with `register_svg_icon` (Task 2).
- Sidebar calendar icon, registered with `register_svg_icon` (Task 2).
- Skeleton, upcoming card and row components and styles (Tasks 2 and 4).

### Differences

- The mockup does not use Discourse's real variable chain, and the placeholder forum chrome is grey.
- The sidebar tooltip is drawn as always visible; in production it shows on hover or focus.
- The pinned dark board shows the dark tokens for the whole card. In production dark follows the OS, not the forum's color scheme (`DESIGN.md` > Known gaps), so a light forum on a dark OS mixes the two.

### Open Review Comments

- None.
