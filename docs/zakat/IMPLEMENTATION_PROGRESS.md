# Zakat implementation progress

## Practical product upgrade — 2026-12-05 (working tree)

- Starting revision: `761f6a49c`, clean `feature/zakat`. No commits, pushes, migrations, service starts or full regression run.
- Added `hanafi-practical-v2` alongside unchanged v1 defaults. The practical engine reuses strict decimal classification/deduction primitives and returns conditional annual projections on known qualifying wealth while retaining unresolved rows.
- Added server-side MetalpriceAPI integration, dated currency-per-gram conversion, bounded network retries, cached failures, rate-limit cooldown and preceding-quote fallback. `METALPRICE_API_KEY` is required for automatic quotes; no live credential was used.
- Added practical native balance/FX reading, explicit continuing ownership/classification facts, grouped revision-locked writes, optional metal inventory, six setup steps, category breakdowns and twelve independent month-end projections.
- New additive migration: `20261205030000_extend_zakat_practical_inputs.rb`. **NOT APPLIED.** Schema snapshot is provisional pending generated PostgreSQL comparison.
- Observed database-free RED → GREEN: projections/categories (12 tests, 41 assertions), metal prices (6/29), metal valuation (3/7), civil Hijri anniversaries (2/2), observation selection (3/5). All passed individually in Ruby 3.4.13/Bundler 2.6.7 inside existing `sure-zakat-baseline-20261205`.
- Focused Ruby lint: 36 files, no offenses. ERB lint: changed LF templates processed without offenses; pre-existing CRLF templates caused BetterHtml tokenizer exceptions, so the directory gate is not green.
- **UNVERIFIED:** Rails integration/model/system tests, migration/schema roundtrip, browser layout, real application records and CI. The container's configured disposable database `sure_zakat_baseline_unit_20261205` is unreachable (`db` DNS does not resolve). No environment setup was attempted.
- In progress: validation and duplicate-valuation audit, principal-window support, Arabic localization, synthetic rendered demo, focused regression handoff and final preservation audit.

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
