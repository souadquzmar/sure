# Zakat implementation progress

## Practical product upgrade — 2026-12-05

The handoff started at `ac11d24fb` on `feature/zakat`, with the earlier upgrade already committed and a clean worktree. This pass retains that implementation and the v1 policy. The two earlier `tmp/zakat_*` diagnostic scripts named in the handoff were absent from the checkout.

The dashboard and setup use [Hanafi practical v2](policies/hanafi-practical-v2.md). Sure's dated closing records supply cash, investment cash and holdings, common accessible crypto, trade and resale property, receivables and liability ceilings. Ownership, qualifying investment proportions, eligible principal and metal details come from contextual confirmations. Personal, rental, operating and third-party property can be excluded. Supported amounts remain visible with the outstanding review items and a conditional annual projection where warranted. The twelve month-end snapshots use native synchronized history and show separately dated estimates.

This pass fixed empty account review, shared quote handling for Nisab and metal inventory, the confirmed native jewelry valuation path, and partial provider refreshes. It added manual gold pricing alongside silver, clear quote dates and provenance, and localized right-to-left Zakat pages. The interface directs users to the relevant setup step for each open item.

### Run locally

Use the existing provisioned Dev Container from the repository root. For automatic metal quotes, set `METALPRICE_API_KEY` in the server environment or the repository's ignored `.env.local` inside the mounted workspace. The optional dated gold and silver fields are under **Assessment settings**. [Metal pricing configuration](metal-pricing.md)

```powershell
docker compose -p sure_devcontainer -f .devcontainer/docker-compose.yml up -d app
docker compose -p sure_devcontainer -f .devcontainer/docker-compose.yml exec app bin/rails db:migrate
docker compose -p sure_devcontainer -f .devcontainer/docker-compose.yml exec app bin/dev
```

The migration command upgrades the selected development database in place. This pass applied `20261205030000` only to disposable PostgreSQL. `bin/dev` runs Rails, Sidekiq and the stylesheet watcher. Open `http://localhost:3000`, sign in, then enable **Preview features** under **Settings → Preferences** to show Zakat in the sidebar.

### Demo

1. In a demo family with USD reporting currency, create a personally owned USD cash account. Set an opening balance of $10,000 dated before the previous month-end. Record a $2,000 inflow this month and wait for Sure to synchronize it.
2. Open Zakat for the inflow date. With Hawl still unconfirmed, see the **$300.00 conditional annual projection** and $12,000 of qualifying cash. Open **Get started** to confirm the account purpose and ownership.
3. For an offline demo only, save synthetic dated quotes of $50/g for gold and $1/g for silver in **Assessment settings**. Add 20 g of 18-karat gold in **Gold and silver**. The $750 scrap-value estimate raises the annual projection to **$318.75**. The silver Nisab is $595.
4. Open **View monthly estimates**. The preceding month-end shows **$250.00** on $10,000. Add a $2,000 outflow dated at that month-end and let Sure synchronize. The month-end becomes **$200.00**. On the assessment date the cash-only estimate becomes **$250.00**, or **$268.75** with the demo jewelry and quote.

### Verification and remaining limits

- PostgreSQL 18 successfully loaded the pre-upgrade schema, applied `20261205030000`, rolled it back, and reapplied it. `db/schema.rb` uses the generated Zakat definitions. Unrelated PostgreSQL dump formatting and index ordering were kept out of the diff.
- Rails boot and Zakat route registration succeeded in the existing Ruby 3.4.13 and Bundler 2.6.7 container. The targeted Rails gate passed with **94 tests and 541 assertions**. It covered native transaction create/edit/date-change/delete, CSV import, reconciliation, authorization and monthly recalculation.
- Headless Chromium passed the three checked-in Zakat system tests and a separate render check with **45 assertions** total. The render check covered the desktop sidebars, monthly navigation, a 390 px dark viewport and right-to-left Arabic. The screenshots were inspected and saved under `tmp/`.
- RuboCop reported zero offenses across 42 Ruby files. ERB lint passed all 11 Zakat templates after normalizing the local Windows checkout line endings. The Zakat templates, presenter and translations contain no `Unavailable` output.
- Live MetalpriceAPI credentials and subscription entitlements remain unverified. The provider tests use mocked current and historical responses, including the documented numeric rate format. Financial verification used synthetic data in disposable databases. Full regression and GitHub CI are assigned to the testing partner.
- Agriculture, livestock, unusual tokens, complex retirement contracts and unusual alloys remain outside automated calculation. Long-term investments need a sourced qualifying proportion. Missing dated prices, FX, ownership, source freshness, or eligibility can leave individual amounts in review.
- Candidate files are the tracked changes under `app/controllers/zakat/`, `app/models/zakat/`, `app/views/zakat/`, `config/locales/views/zakat/`, `test/`, `db/schema.rb` and this progress record. `git diff --name-only` lists the exact files. The verification scripts, copied schema dump and screenshots under ignored `tmp/` are local artifacts.

## Phase 1 — Foundation

- Added the four private input tables, exact-date models, typed v1 contract, and revision-checked metadata writer.
- Files added under `db/migrate/`, `app/models/zakat/`, and `docs/zakat/`.
- Next task: connect authorized closing balances, dated currency rates, and source quality checks.
- Verification: **UNVERIFIED**. Automated suites and migration execution are deferred.

## Phase 2 — Financial data

- Added the authorized live reader, native closing balance selection, source-quality checks and exact-date stored FX.
- Added `assessment_reader.rb`, `source_quality.rb`, and `fx_reader.rb` under `app/models/zakat/`.
- Next task: calculate and explain the supported cash base, and gate complete estimates on approved policy and evidence.

## Phase 3 — Calculation

- Added the pure cash engine, structured breakdown, lunar endpoint and continuity rules, and policy-gated debt/threshold logic.
- Added `policy.rb`, `engine.rb`, and `reason_codes.rb`. The production policy registry remains empty pending a reviewed Hanafi policy record.
- Next task: connect the reader and engine to authenticated Sure pages and forms.

## Phase 4 — Web interface

- Connected the live Zakat page and dated setup, asset and debt forms to the preview-gated Sure layout.
- Added Zakat controllers, presenter, views and locale files. Updated `config/routes.rb` and the application navigation. The schema snapshot mirrors the migration and still needs comparison with a PostgreSQL-generated dump.
- Next task: review native synchronization and verify authorization, privacy and historical integration in test code.

## Phase 5 — Historical integration

- The Zakat GET reads fresh source rows and uses the application’s native sync-completion toast to refresh the selected URL. Pending, failed and stale account runs are surfaced with their existing state.
- Next task: cover the real transaction, balance-update and import paths in regression tests.

## Phase 6 — Privacy and preservation

- Scoped reads and writes to active access and the effective user. Added revision checks, request redaction and private response cache controls. Native finance code, providers, dependencies and test infrastructure are unchanged.
- The only existing paths edited were the schema, routes, navigation layout and approved parameter filter initializer.
- Next task: finish the focused coverage, demo and verification handoff.

## Phase 7 — Handoff

- Added feature coverage under `test/models/zakat/`, `test/controllers/zakat/`, `test/integration/zakat*_test.rb`, `test/system/zakat_assessment_test.rb`, and `test/support/zakat_test_data.rb`.
- Added `product.md`, `rules.md`, `architecture.md`, `demo.md`, and `verification.md` under `docs/zakat/`.
- Current status: integrated cash preview implemented. Complete production estimates and policy-dependent deductions await the approvals in [rules.md](rules.md). Source histories with insufficient evidence remain in review.
- **UNVERIFIED**: all new and existing automated suites, browser behavior, migration apply/rollback, generated-schema comparison and CI. No RED/GREEN results recorded.
- Static audit: the working changes match the approved manifest, the four new tables leave existing schema text intact, and the English and Arabic locale keys and interpolations match.
- Next task: the testing team applies the migration in a disposable test database and runs the focused checks in [verification.md](verification.md), followed by the existing full gates at the authorized candidate revision.

## Monetary policy activation

- Registered the team-approved `hanafi-monetary-v1` policy for the limited cash preview. Dates saved before activation require confirmation under the active policy on both endpoints.
- Added production-policy coverage for exact silver Nisab, complete cash estimates, final half-up rounding, old settings, unsupported debt, and missing quote sources. Policy-specific synthetic tests remain available for isolated rule cases.
- **UNVERIFIED**: automated feature and regression suites remain deferred. Test cases were written before activation code. RED and GREEN execution remain unobserved.
- Next task: run the focused Zakat checks and full verification at the authorized candidate revision. [Verification handoff](verification.md)

## Targeted CI repair for `1dfb3396c`

- Native CSV import setup jumped from stored CSV to `ImportJob`. The publisher iterates materialized rows, so it completed with zero entries. The test now configures the column mappings and publishes through the signed-in import routes, runs the real import and sync jobs, and checks the persisted outflow, the USD 10,500 historical closing balance, and the USD 262.50 estimate.
- The backdated transaction submission supplied the delegated type without the nested attributes that build the required `Transaction`, causing the 422. The test now submits the native outflow fields with a blank optional category. It checks the persisted expense and retains all edits, the date move in both directions, deletion, and the resulting history and assessments.
- The browser passed an ISO string to Capybara’s date input. That takes the text-entry path in Selenium and can leave the exact quote date unset or incorrect. The test now passes a `Date`, checks the field value and the saved private quote and policy, and verifies that only the quoted date shows a USD 5,950 threshold. The missing start threshold and estimate remain unavailable while the assessment needs review. The engine already supports this distinction. [Capybara Selenium date handling](https://github.com/teamcapybara/capybara/blob/3.40.0/lib/capybara/selenium/node.rb#L292-L297)
- Changed `test/integration/zakat_recalculation_test.rb`, `test/system/zakat_assessment_test.rb`, this progress record, and `docs/zakat/verification.md`. All three corrections affect newly added test setup and assertions.
- **UNVERIFIED.** Both focused commands stopped before Rails boot because Ruby was unavailable. The three failures are from the supplied CI results for `1dfb3396c`. The corrected tests still need a targeted run and GitHub CI on an authorized revision. [Verification record](verification.md#targeted-ci-repair-for-1dfb3396c)
