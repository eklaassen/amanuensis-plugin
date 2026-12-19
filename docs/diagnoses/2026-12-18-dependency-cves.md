# Diagnosis report: open dependency CVEs that Dependabot does not clear

## Symptom

"the vulnerabilities and CVEs reported on this repository in my CI runs"

- 25 open Dependabot alerts: `rack`, `activesupport` (Gemfile.lock) and `fast-uri`, `shell-quote`, `source-map-js`, `cross-spawn`, `minimatch`, `postcss-selector-parser` (pnpm-lock.yaml). No open code scanning alerts.
- The npm "Dependabot Updates" runs fail with `security_update_not_possible`.
- No CVE ID was found in the logs of the 32 CI, CodeQL and agent runs searched (newest 40, skipped runs excluded). This report assumes the alerts and Dependabot runs are what was meant.

All affected packages are development (lint) dependencies. CI's linting job installs from both lockfiles.

## Red command

```bash
pnpm audit; ruby -e 'l=File.read("Gemfile.lock");bad={"rack"=>"3.2.9","activesupport"=>"8.1.4.1"}.select{|g,v|Gem::Version.new(l[/^    #{g} \((.*)\)/,1])<Gem::Version.new(v)};puts "below patched: #{bad.keys.join(", ")}";exit bad.empty? ? 0 : 1'
```

```
20 vulnerabilities found
Severity: 2 low | 9 moderate | 7 high | 2 critical
below patched: rack, activesupport
```

`pnpm audit` counts advisories Dependabot does not list as open (`brace-expansion`, `semver`), so the two totals differ.

## Minimal repro

With the committed `package.json`, `pnpm-lock.yaml` and `.npmrc` copied to an empty directory:

```bash
pnpm update fast-uri@4.2.4 --lockfile-only --no-save -r
```

`pnpm-lock.yaml` still has `fast-uri@3.1.6`. This is the command Dependabot runs.

## Root cause

**npm.** The lockfile has not changed since 2026-08-29, and Dependabot cannot move these transitive entries. A full re-resolve does.

- Prediction: a full `pnpm update --lockfile-only` clears alerts that a targeted update leaves.
- Evidence: targeted updates left `fast-uri` 3.1.6, `shell-quote` 1.9.0 and `source-map-js` 1.2.1. The full update gave 3.1.9, 1.12.0 and 1.3.0, and `pnpm audit` fell from 20 to 2.
- `shell-quote` also has a parent pin: `concurrently` 9.2.4 requires exactly 1.9.0; 9.2.5 allows the patched version.

**minimatch (the 2 that remain).** `eslint` 10.6.0 (`^10.2.4`) and `editorconfig` 3.0.2 keep `minimatch` 10.2.6. The patched version is 11.0.8. `eslint` is pinned exactly by the `@discourse/lint-configs` peer range, in 3.2.0 and in the latest 3.13.0. An override of `minimatch@<11.0.8` to `^11.0.8` gave `No known vulnerabilities found` (audit only; lint not run with it).

**Ruby.** The open Dependabot PR (eklaassen/amanuensis-plugin#49, created 2026-11-10) bumps `rack` only to 3.2.8. Later runs deferred to that existing PR. `bundle lock --update` resolves `rack` 3.2.9 and `activesupport` 8.1.4.1, so nothing blocks the upgrade. Why Dependabot never refreshed the PR was not established.

## Rejected hypotheses

- **A version constraint in this repo blocks the upgrades.** The full re-resolve cleared all but `minimatch` with `package.json` and `Gemfile` unchanged.
- **Dependabot security updates are turned off.** The repo API reports them enabled and not paused.
- **CI does not use these lockfiles.** The linting job runs `pnpm install --frozen-lockfile` and `bundle install` in the plugin directory.
- **CodeQL is the source.** No open code scanning alerts.

## Proposed seam

The two lockfiles, checked by the red command.

- Catches: any locked version with a known advisory (npm), and `rack` / `activesupport` below today's patched versions (Ruby).
- Misses: future Ruby advisories, and lint behavior changes from newer packages. No unit test fits a lockfile change.

## Fix direction

1. Re-resolve both lockfiles in full, rather than package by package.
2. Add a `minimatch` override to 11.0.8 or later. It crosses a major version under `eslint` and `editorconfig`, so lint must be run to confirm it. If it breaks, the alternative is to leave those 2 moderate alerts until `@discourse/lint-configs` allows a newer `eslint`.
3. Close eklaassen/amanuensis-plugin#49 as superseded.

Optional, separate from this fix: a scheduled full lockfile refresh, since Dependabot will hit the same limit again.

## Verification

- The red command: `No known vulnerabilities found`, exit 0 for the Ruby check.
- `pnpm install --frozen-lockfile && pnpm lint`
- `bundle install && bundle exec rubocop && bundle exec stree check Gemfile $(git ls-files '*.rb')`
- Revert-the-fix check: restore the old lockfiles, the red command fails; reapply, it passes.
- `grep -rn "\[DEBUG-" . --exclude-dir=node_modules --exclude-dir=docs` returns nothing.

## Next

`Next: /tdd docs/diagnoses/2026-12-18-dependency-cves.md`
