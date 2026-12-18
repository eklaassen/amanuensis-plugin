---
name: Amanuensis Plugin
defaultTheme: light
themes:
  - light
  - dark
breakpoints:
  sm: 600
stylingEngine: vanilla-css-tokens
---

# Amanuensis Plugin Design System

Extracted from the code as it stands, not a redesign. Where the code disagrees with itself, this file records the dominant convention and lists the exceptions as known gaps.

## Overview & Philosophy

A Discourse plugin that shows a writers' room's meeting records (meetings, pipeline, outcomes, uploads) inside the forum. Users are forum members who are already inside Discourse's app shell, so the plugin should look like a quiet guest of the forum, not a separate product.

- **Defer to Discourse.** Colors for text, surfaces, links and borders resolve through Discourse's own variables first, with a plugin token as the last fallback.
- **Plugin tokens own the status palette.** Success, danger, warning, info and the NotesBot/foldable tones have no Discourse equivalent, so they come only from `--amanuensis-*` tokens.
- **Plain markup, em-based type.** Small `.gjs` templates and one stylesheet; no CSS framework, no webfonts.

- **Source of truth:** `assets/stylesheets/amanuensis.scss` (tokens at the top of the file)
- **Component directory:** `assets/javascripts/discourse/components/`
- **Theme switching:** the `@media (prefers-color-scheme: dark)` block on `:root` swaps the `--amanuensis-*` values. There is no `data-theme` attribute. Discourse's own variables follow the forum's chosen color scheme instead (see Known gaps).

## Colors

Product code uses semantic tokens. Raw hex values appear only in the token definitions at the top of `amanuensis.scss`.

The dominant chain for anything Discourse also styles is `var(--d-content-X, var(--<discourse-var>, var(--amanuensis-<token>)))`, for example `var(--d-content-border, var(--primary-low, var(--amanuensis-border)))`.

### Brand/Action

| Token | light | dark | Use |
| --- | --- | --- | --- |
| `--amanuensis-link` | `#08c` | `#5eb3f5` | Links, active chip fill, upload progress bar. Chain: `--d-content-link`, `--tertiary` |
| (literal `#fff`) | `#fff` | `#fff` | Text on the active chip. Not a token (see Known gaps) |

### Surfaces & Lines

| Token | light | dark | Use |
| --- | --- | --- | --- |
| `--amanuensis-surface-bg` | `#fff` | `#161616` | Page background. Chain: `--d-content-background`, `--secondary` |
| `--amanuensis-card-bg` | `#fff` | `#242424` | Meeting card. Chain: `--d-content-card-background`, `--secondary` |
| `--amanuensis-border` | `#e0e0e0` | `#3a3a3a` | Borders and dividers. Chain: `--d-content-border`, `--primary-low` |
| `--amanuensis-hover-bg` | `#e9e9e9` | `#333` | Source badge fill, button fill, progress track. Chain for the badge: `--d-hover-background` |
| `--amanuensis-foldable-bg` | `#faf6ef` | `#2a2620` | Foldable (NotesBot transcript) section |
| `--amanuensis-foldable-hover-bg` | `#f5efe4` | `#332e26` | Foldable header hover |
| `--amanuensis-transcript-bg` | `#fefcf7` | `#26241f` | Transcript body |

### Text Roles

| Token | light | dark | Use |
| --- | --- | --- | --- |
| `--amanuensis-surface-fg` | `#222` | `#e4e4e4` | Body copy. Chain: `--d-content-color`, `--primary` |
| `--amanuensis-muted-fg` | `#888` | `#9a9a9a` | Secondary copy, meta rows, empty state. Chain: `--d-content-color-soft`, `--primary-medium` |

### Semantic Status

| Token | light | dark | Use |
| --- | --- | --- | --- |
| `--amanuensis-success-bg` / `-fg` | `#e6f7e6` / `#2a8a2a` | `#1a3a1a` / `#6fd66f` | Complete, succeeded, canon applied, upload success |
| `--amanuensis-danger-bg` / `-fg` / `-border` | `#fde8e8` / `#c0392b` / `#f5c6cb` | `#4a1f1f` / `#f28b8b` / `#6b2c2c` | Failed, error banner, upload error |
| `--amanuensis-warning-bg` / `-fg` | `#fef6e0` / `#b8860b` | `#4a3c14` / `#e8c468` | Pending, retrying, canon pending |
| `--amanuensis-info-bg` / `-fg` | `#e0f0fe` / `#1a6fb5` | `#142f4a` / `#6fb3ea` | In-flight pipeline states, canon reviewed |
| `--amanuensis-notesbot-bg` / `-fg` | `#f0e6d0` / `#8b6914` | `#3a3018` / `#d4b878` | NotesBot badge and meta |

## Typography

### Font Stacks & Weights

| Role | Stack | Weights | Loading |
| --- | --- | --- | --- |
| Body / UI | `-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Oxygen, Ubuntu, sans-serif` (on `.amanuensis-page`) | 400, 600, 700 | system |
| Summary prose | `Georgia, "Times New Roman", serif` | 400 | system |
| Monospace data | `"SF Mono", Monaco, "Cascadia Code", monospace` | 400 | system |

Inside Discourse's app shell the forum's own font applies. The stack above is only used where `.amanuensis-page` is the root.

### Composite Type Scale

No named scale exists. Sizes are `em` multiples of the surrounding text. The values in use, most common first:

| Name | Size | Weight | Stack | Use |
| --- | --- | --- | --- | --- |
| page title | `1.6em`, line-height `1.3` | 700 | Body / UI | `.amanuensis-header h1` |
| card title | `1.05em` | 600 | Body / UI | `.amanuensis-meeting-title` |
| body | `1em` | 400 | Body / UI | Default |
| meta / label | `0.82em` to `0.9em` | 400 to 600 | Body / UI | Meta rows, chips, links, table cells |
| badge | `0.78em`, uppercase, `0.03em` tracking | 600 | Body / UI | `.amanuensis-badge` |

## Spacing & Layout

### Base Spacing Scale

No spacing tokens exist. The de-facto scale is a 4px rhythm: `2, 4, 6, 8, 12, 16, 20, 24, 28` px. `16px`, `8px` and `12px` are the most used.

### Derived Gaps, Padding & Hit Targets

- Page container: `max-width: 800px`, padding `24px 20px` (`16px 12px` at `sm`)
- Card padding: `16px 18px`; list gap between cards: `12px`
- Badge padding: `3px 10px`; chip padding: `5px 12px`; button padding: `9px 18px`
- Section gap: `28px`; meta-row gap: `6px 16px`
- Minimum hit target: not enforced. Chips (`5px 12px` plus text) and the badge-sized links are under 32px tall (see Known gaps)

### Breakpoints

| Key | Max width | Layout change |
| --- | --- | --- |
| `sm` | 600px (`@media (width <= 600px)`) | `.amanuensis-container` padding shrinks to `16px 12px`. No other breakpoint exists |

## Surfaces, Borders & Motion

### Radii & Borders

- `10px`: cards, error banner, upload messages (the dominant radius)
- `6px`: `.amanuensis-button`
- `20px`: badges and chips (pill)
- `999px`: progress track; `50%`: timeline marker
- Borders are `1px solid` using the border chain; the active nav link uses a `2px` bottom border in the link color.

### Shadows & Focus Ring

- One shadow: `box-shadow: 0 2px 8px rgb(0, 0, 0, 0.08)` on `.amanuensis-meeting-card:hover`, with a link-colored border.
- No focus ring is defined. Interactive elements rely on browser or Discourse defaults (see Known gaps).

### Motion

- `transition: box-shadow 0.15s, border-color 0.15s` on the meeting card
- `transition: width 0.2s ease` on the upload progress bar
- No `prefers-reduced-motion` handling. The transitions are short and non-essential.

## Components

Use these before writing new markup or classes. All paths are under `assets/javascripts/discourse/components/` unless noted.

### Display

| Component / class | Path | Props & variants | Required states |
| --- | --- | --- | --- |
| `<AmanuensisBadge>` | `amanuensis-badge.gjs` | `@label`, `@variant` (maps to `.amanuensis-badge-<variant>`: status, `canon-*`, `notesbot`, `source`, stage outcomes, and the upcoming-card variants `agenda`, `no-agenda`, `cancelled`, `now`) | default |
| `<AmanuensisMeetingBadges>` | `amanuensis-meeting-badges.gjs` | `@meeting` with `status`, `canon_status`, `source`, `source_label` | default |
| `<AmanuensisLocalTime>` | `amanuensis-local-time.gjs` | `@timestamp` (ISO-8601 UTC), `@relative`, optional `@format` (moment format string). Renders in the viewer's Discourse time zone, raw UTC in `title` | value, empty (`—`), malformed (raw string) |
| `<AmanuensisMetadataItem>` | `amanuensis-metadata-item.gjs` | `@label`, `@value` or `@timestamp` | default |
| `<AmanuensisIcon>` | `amanuensis-icon.gjs` | `@name` (`clock`, `mic`, `clipboard`), `@size`, `@class` | default |
| `<AmanuensisUpcomingCard>` | `amanuensis-upcoming-card.gjs` | none; reads `service:amanuensis-upcoming-meetings`. Rendered by the `discovery-list-container-top` connector | loading (skeleton), ready, empty, error (renders nothing) |
| `<AmanuensisUpcomingRow>` | `amanuensis-upcoming-row.gjs` | `@meeting` with `title`, `starts_at`, `ends_at`, `status`, `has_agenda`, `url` | linked, no `url`, cancelled, untitled, in progress |
| `<AmanuensisAgendaModal>` | `amanuensis-agenda-modal.gjs` | `@model.topic`, `@closeModal`; reads `service:amanuensis-agenda-flag`. Opened by the `amanuensis-agenda` topic footer button (`.amanuensis-agenda-button`, 240px maximum, ellipsis) | new, edit, saving, error, scheduled meanwhile |
| `<AmanuensisHistoryCard>` | `amanuensis-history-card.gjs` | `@entry` | default |
| `<AmanuensisProposalItemCard>` | `amanuensis-proposal-item-card.gjs` | `@item` | default, edited |
| `<AmanuensisStageTimeline>` | `amanuensis-stage-timeline.gjs` | `@runs` | entries, empty, failure |
| `.amanuensis-meeting-card` | `assets/stylesheets/amanuensis.scss` | Block link card with header, title, badges and meta row | default, hover |
| `.amanuensis-chips` / `.amanuensis-chip` | `assets/stylesheets/amanuensis.scss` | Filter pills, `.amanuensis-chip-active` | default, hover, active |

### Feedback

| Component / class | Path | Props & variants | Required states |
| --- | --- | --- | --- |
| `<AmanuensisEmpty>` | `amanuensis-empty.gjs` | `@message` | default |
| `<AmanuensisError>` | `amanuensis-error.gjs` | `@message` | default |
| `.amanuensis-upload-message-success` / `-error` | `assets/stylesheets/amanuensis.scss` | Result banners for the upload form | success, error |

### Actions

| Component / class | Path | Props & variants | Required states |
| --- | --- | --- | --- |
| `.amanuensis-button` | `assets/stylesheets/amanuensis.scss` | Plain button style | default, disabled (`opacity: 0.55`) |

## Accessibility

- WCAG 2.2 AA contrast: 4.5:1 for body text, 3:1 for large text and UI boundaries, in every theme
- A visible `:focus-visible` ring on every interactive element
- Hit targets of at least 32px
- Every control has an accessible name; icon-only controls set one explicitly
- Modals trap focus, close on Escape, and return focus to the trigger
- Asynchronous status changes are announced through live regions
- Tests query by role and label, not by class name or test id where a role exists

These are the target rules. Today the code does not meet all of them, so see Known gaps.

### Known gaps

Measured with the WCAG relative-luminance formula on the token pairs above.

- **Contrast below 4.5:1 for small text, light theme:** `muted-fg` on `card-bg` 3.54; `link` on `surface-bg` 3.89; `success-fg` on `success-bg` 3.95; `warning-fg` on `warning-bg` 3.02; `notesbot-fg` on `notesbot-bg` 4.10; the `source` badge (`muted-fg` on `hover-bg`) 2.92; the active chip's `#fff` on `link` 3.89.
- **Dark theme:** only the `source` badge falls short, at 4.49:1.
- Badges use only plugin tokens, with no Discourse chain, so these values are what renders.
- **No focus ring** is defined anywhere in the stylesheet.
- **No `prefers-reduced-motion` handling.**
- **No spacing, radius or type-size tokens.** Values are literals.
- **Dark mode follows the OS, not the forum.** The `--amanuensis-*` tokens switch on `prefers-color-scheme`, but Discourse's variables follow the forum's chosen color scheme. A light forum on a dark OS gets a light card with dark-theme status badges.
- **Stale comment** at the top of `amanuensis.scss` says these pages "render outside the Discourse app layout". Every `/amanuensis/*` page is an Ember route inside the app shell now, so the Discourse variables are defined and the plugin-token fallbacks are mostly dead for text, surface and border colors.
- **Hardcoded literal:** `color: #fff` on `.amanuensis-chip-active`.
- **Missing badge variants:** `scheduled` has no `.amanuensis-badge-<variant>` rule yet (`cancelled` was added with the upcoming card).

## Do's and Don'ts

**Do**

- Use semantic tokens and the components above
- Follow the existing chain `var(--d-content-X, var(--<discourse-var>, var(--amanuensis-<token>)))` for text, surface, border and link colors
- Add new status colors as `--amanuensis-*` tokens with both a light and a dark value
- Run `pnpm lint` before pushing (stylelint with `@discourse/lint-configs`, prettier, eslint)

**Don't**

- Hardcode colors or dimensions in product code (the lone `#fff` above is a known exception, not a precedent)
- Import a CSS framework or a webfont
- Use `.amanuensis-page` as a root: it sets its own font and background, and no template uses it today
- Assume the Discourse variables are undefined; they are defined on every `/amanuensis/*` page and on discovery pages
