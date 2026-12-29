# Amanuensis Plugin

A [Discourse](https://www.discourse.org/) plugin for viewing Writers' Room meeting records from [Amanuensis](https://github.com/eklaassen/amanuensis).

## Features

- **Meetings list** — card-based view of all meetings with status badges and source indicators
- **Meeting detail** — metadata, AI summaries (Google Meet), vintage NotesBot transcripts, proposal items, applied change history
- **Upcoming meetings** — a card at the top of the discovery pages and a sidebar link show the next meetings from the Amanuensis calendar (viewers only). The plugin proxies `GET /v1/plugin/upcoming-meetings` through `GET /amanuensis/api/upcoming-meetings` and caches the reply for 60 seconds; a failed request hides the widgets rather than showing an error
- **Agenda suggestions** — writers (staff and the writing group) get an "Add to agenda" button under each topic, with an optional note. It shows who suggested the topic, and is disabled once the topic is on an agenda. Agendas are built in the Amanuensis web app. The plugin proxies `/v1/plugin/agenda-candidates` through `/amanuensis/api/topics/:topic_id/agenda-flag`, caches reads for 60 seconds and limits each non-staff writer to 20 changes an hour. It needs the admin key, and the forum must be connected to the Amanuensis project under the same URL
- **Group-based access** — restrict viewing to a designated Discourse group
- **NotesBot support** — foldable vintage transcript view with speaker-colored chat rendering

## Installation

Add the plugin to your Discourse `plugins/` directory:

```bash
cd /var/discourse/plugins
git clone https://github.com/eklaassen/amanuensis-plugin.git
cd /var/discourse
./launcher rebuild app
```

## Configuration

Configure via Discourse admin settings (`/admin/site_settings/category/plugins`):

| Setting | Description |
|---|---|
| `amanuensis enabled` | Enable the plugin |
| `amanuensis api url` | Amanuensis API base URL. Must be `https` and resolve to a public address; `http://localhost` also works in development |
| `amanuensis api secret` | Bearer token for API auth |
| `amanuensis admin key` | Admin key for meeting ingestion and agenda suggestions |
| `amanuensis viewing group` | Discourse group allowed to view meetings |
| `amanuensis writing group` | Discourse group allowed to upload recordings and suggest topics for the agenda |

## Development

Plugin structure:

```
app/controllers/amanuensis/   # Rails controllers
app/views/amanuensis/         # ERB templates
assets/stylesheets/           # SCSS stylesheets
config/settings.yml           # Plugin settings
plugin.rb                     # Entry point and routes
```

### Running tests locally

This repo has no Gemfile or `rails_helper.rb` of its own — a Discourse plugin
isn't a standalone app, it only runs loaded into a full copy of Discourse
core (see `spec/requests/amanuensis/uploads_api_controller_spec.rb`'s
`sign_in`, `Fabricate`, `SiteSetting` — none of those exist in this repo).
So running the RSpec suite, locally or in CI, means having an entire second
application around to boot it in.

`script/test-local` sets that up with Docker, using the same
`discourse/discourse_test:slim` image and setup steps as the `plugin-tests`
CI job (`.github/workflows/ci.yml` → `discourse/.github`'s reusable
`discourse-plugin.yml` workflow), so a local pass means the same thing a CI
pass does. It keeps a `discourse/discourse` core checkout in
`~/projects/discourse-testenv/core` (override with `DISCOURSE_TESTENV_DIR`)
and live bind-mounts *this* working directory into the container at
`plugins/amanuensis` — edits here are visible inside the container
immediately, no rebuild or re-sync step.

```bash
script/test-local up      # first run: ~15-30 min, pulls the image, installs gems + JS deps, migrates a test DB
script/test-local test    # bin/rspec, everything except spec/system (see below)
script/test-local test plugins/amanuensis/spec/requests/amanuensis/uploads_api_controller_spec.rb
script/test-local down    # stop and remove the container
```

`up` is safe to re-run, and it's how you catch up with CI. Every run:

1. Moves the core checkout to `latest`, the ref CI tests against (override
   with `DISCOURSE_CORE_REF`). It stops rather than overwrite edits you made
   there.
2. Pulls a newer test image. If there's a local copy and the pull fails or
   takes longer than 600 seconds (override with `DISCOURSE_PULL_TIMEOUT`),
   it warns and uses the local one. With no local copy it waits up to an hour
   (`DISCOURSE_FIRST_PULL_TIMEOUT`), then fails. A new image can take 20
   minutes on a slow link; finished layers are kept, so the next `up` picks up
   where it left off.
3. Runs `bundle install` and `pnpm install`. Both are cached in the core
   checkout, so this is quick when nothing changed.
4. Creates a new container and migrates a new test database.

The core checkout and container names are shared by all your clones and
worktrees of this repo. `test` refuses to run in a container started from a
different directory; run `up` there first. `up` in one of the two containers
(plain or `--browsers`) can move core under the other, so re-run `up` for
that one too before you use it.

Needs Docker running and roughly 3-4 GB of free disk for the image, core
checkout, gems, and JS deps combined.

#### System specs (`spec/system/**`)

These drive a real browser and need Chromium, which the plain container
above doesn't have — add `--browsers` to every subcommand to use
`discourse_test:slim-browsers` instead, in its own separate container.

A browser loads built JavaScript, not your source files, so every
`test --browsers` first runs CI's "Ember Build" step
(`script/assemble_ember_build.rb`). Unchanged core and plugin code is reused.
When core has moved, that step downloads prebuilt assets; if the download
stalls for 60 seconds it gives up and builds them itself, which is slower.

```bash
script/test-local up --browsers
script/test-local test --browsers                                    # everything, including spec/system
script/test-local test --browsers plugins/amanuensis/spec/system/amanuensis_upload_spec.rb
script/test-local down --browsers
```

The plain (non-`--browsers`) `test` command explicitly excludes
`spec/system` from its default whole-suite run — that container has no
browser to run them in at all — matching CI's own `backend_tests`/
`system_tests` split in `discourse-plugin.yml`, which excludes it there for
the same reason.

## License

MIT
