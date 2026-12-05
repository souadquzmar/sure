# Zakat verification handoff

**UNVERIFIED.** Regression, feature, browser, encryption, migration and release checks are deferred to the testing team. Use an isolated database with the repository’s standard CI services and environment. Record the exact tested revision and all results before merge. The original baseline reference is `fc05655241c5e77784a5c0d7409d58169d0cde19`. Prior clean-snapshot Node results and Windows line-ending failures are recorded in the baseline. [Baseline](to-be/REGRESSION_BASELINE.md)

## Focused checks in the test environment

```bash
RAILS_ENV=test bin/rails test:prepare
RAILS_ENV=test bin/rails test test/models/zakat test/controllers/zakat test/integration/zakat*_test.rb
RAILS_ENV=test DISABLE_PARALLELIZATION=true bin/rails test test/system/zakat_assessment_test.rb
```

Run the migration apply, rollback and reapply in a disposable test database that has the prior schema. Compare the generated schema with `db/schema.rb`, including all four tables, UUID defaults, constraint names, indexes and cascading foreign keys. Check the lifecycle tests and verify the rollback’s impact on an isolated fixture before considering a populated environment.

## Full pre-merge checks

```bash
RAILS_ENV=test bin/rails test
RAILS_ENV=test DISABLE_PARALLELIZATION=true bin/rails test:system
RAILS_ENV=test bundle exec rspec
node --test test/javascript/*_test.mjs test/javascript/utils/*_test.mjs
bin/rubocop -f github
bundle exec erb_lint ./app/**/*.erb
npm run lint
bin/brakeman --no-pager
```

Confirm every `test_unit` and `test_system` shard and aggregate check, the encryption run with ephemeral keys, API documentation specs, Ruby and JavaScript lint, Brakeman and dependency scans in the existing CI workflow. The test plan lists existing finance, access, import and sync regressions for the handoff and the separate Node check. [CI workflow](../../.github/workflows/ci.yml), [Regression plan](to-be/13_TEST_REGRESSION_PLAN.md)

The new tests cover the private metadata writer, dated evidence and FX, Hanafi cash arithmetic under a test-only policy, request filtering and authorization, source preservation after annotations, lifecycle, real native history changes and the browser’s handling of an actual sync stream message. The browser test delivers the captured message through Turbo because the test Cable adapter records broadcasts. Verify real transport and mobile overflow in the preview environment with the standard layout.

## Targeted CI repair for `1dfb3396c`

**UNVERIFIED.** The repair is in the working tree on `feature/zakat` at `1dfb3396c`. The previous successful workflow revision supplied by the team is `6d063f1`. At `1dfb3396c`, the supplied logs report failures in `test_unit (2/2)` and `test_system (2/3)` and their aggregates. The other unit and system shards, `test_api_docs`, `lint`, `lint_js`, `scan_ruby`, and `scan_js` passed at that revision. The supplied failure logs identify three new Zakat tests.

| Reported failure | Root cause and repair | Scope |
| --- | --- | --- |
| Native CSV import completed with no entry | The test started `ImportJob` with raw CSV and no materialized rows. It now uses the signed-in configuration and publication routes, runs `ImportJob` followed by native family and account sync, and checks the imported entry, closing cash, and estimate. | New test setup and assertions in `test/integration/zakat_recalculation_test.rb` |
| Backdated create returned HTTP 422 | The request supplied `entryable_type` without the nested attributes that instantiate the required delegated `Transaction`. The request now uses the form’s outflow convention and submits a blank optional category. The test still covers the real create, amount edit, date moves, delete, and sync. | New test setup and assertions in `test/integration/zakat_recalculation_test.rb` |
| Browser assessment showed both thresholds as unavailable | The string passed to the date field uses Selenium text entry. Supplying a `Date` uses Capybara’s ISO date assignment. The test now checks the field value and private persistence under `hanafi-monetary-v1`, the USD 5,950 assessment-date threshold, the unavailable start threshold and estimate, and the absence of a threshold on the neighboring date. The existing reader, engine, and presenter already support displaying a valid end threshold while the assessment needs review. [Capybara date setter](https://github.com/teamcapybara/capybara/blob/3.40.0/lib/capybara/selenium/node.rb#L292-L297), [String handling](https://github.com/teamcapybara/capybara/blob/3.40.0/lib/capybara/selenium/node.rb#L546-L551) | New test setup and assertions in `test/system/zakat_assessment_test.rb` |

The repair also updates this record and `IMPLEMENTATION_PROGRESS.md`. The diff covers those four files. It is limited to new feature tests and the two handoff records.

| Local verification | Exit | Evidence |
| --- | --- | --- |
| `ruby bin/rails test test/integration/zakat_recalculation_test.rb` with `RAILS_ENV=test` | 1 | PowerShell could not find Ruby. Rails did not boot and no tests ran. |
| `ruby bin/rails test test/system/zakat_assessment_test.rb` with `RAILS_ENV=test` and `DISABLE_PARALLELIZATION=true` | 1 | PowerShell could not find Ruby. Rails did not boot and no tests ran. |
| `git diff --check` | 0 | No whitespace errors in the repair diff. |

No test container was running, and the available Ubuntu WSL environment had no test toolchain. The root-cause analysis is based on the supplied CI failures and source inspection. The browser submission and corrected runs remain unverified. No local RED or GREEN was observed. The targeted regression gate is **BLOCKED** pending execution of both complete files in the isolated CI environment. Full verification is deferred to the testing team. Merge readiness is unverified.
