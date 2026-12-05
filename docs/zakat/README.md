# Zakat in Sure

FTS Hackathon submission and maintainer reference for `feature/zakat`. The reference implementation is `d2a566f1e`. The branch diverged from `main` at `fc05655241c5e77784a5c0d7409d58169d0cde19`.

## Contents

1. [Feature overview](#1-feature-overview)
2. [Zakat research and rule decisions](#2-zakat-research-and-rule-decisions)
3. [Product and user experience](#3-product-and-user-experience)
4. [Technical architecture](#4-technical-architecture)
5. [Database design](#5-database-design)
6. [Calculation engine](#6-calculation-engine)
7. [MetalpriceAPI integration](#7-metalpriceapi-integration)
8. [Security and privacy](#8-security-and-privacy)
9. [Testing and quality assurance](#9-testing-and-quality-assurance)
10. [Installation and configuration](#10-installation-and-configuration)
11. [Limitations and future work](#11-limitations-and-future-work)
12. [References](#12-references)

## 1. Feature overview

A person preparing a Zakat assessment must identify their own qualifying wealth, value it on a relevant date, establish eligibility, and explain exclusions and deductions. A generic net-worth total mixes many of these inputs. Re-entering balances into a separate calculator also loses the connection to later corrections and historical records.

Sure already holds dated accounts, cash balances, liabilities, holdings, currencies and source history. Zakat reuses those records and asks for the facts that personal-finance data cannot establish, including beneficial ownership, the purpose of property or investments, and confirmation of the lunar holding period. The intended user is an individual assessing their own wealth, including their confirmed share of jointly held assets in a Sure family.

The feature is a per-user, preview-gated web experience available in English and Arabic. It implements the team’s scoped Hanafi monetary policy, explains the calculation per asset, and offers twelve independent month-end views. Results may be a completed-Hawl assessment, a conditional annual projection, or an assessment needing further information. The calculation provides guidance within its supported evidence and policy scope. Complex obligations and personal rulings remain matters for qualified review.

| Scope | Delivered behavior |
| --- | --- |
| Native financial sources | Reads authorized dated deposits, investment cash and holdings, other asset balances, certain crypto holdings and liability balances. |
| Private confirmations | Stores ownership, purpose, exclusions, dated eligibility, qualifying principal and a limited precious-metal inventory. |
| Common monetary assets | Supports owned qualifying cash and selected metals, trading assets, sourced investment shares, simple collectible receivables and named cryptocurrencies under explicit rules. |
| Historical views | Recomputes from current authorized materialized history after native Sure sync. Each selected month is an independent assessment date. |
| Payments and other frameworks | A confirmed-obligation register, payment tracking, general off-platform asset ledger, AI decisions and additional schools remain outside the shipped web feature. |

## 2. Zakat research and rule decisions

The team combined three strands of research. The Islamic research compared classical and contemporary sources across cash, Nisab and Hawl, metals, property, income, debt, investments, business inventory, agriculture and livestock. Product discovery traced the Sure dashboard, accounts, transaction detail, bills, reports, plans and portfolio to learn what a user could reuse or confirm. Technical discovery followed the Rails source, migrations, access scopes and sync services at the pre-feature revision. The technical team also reported one local Docker start with 8,425 synthetic records. That observation is separate from balance completeness and test evidence.

The hackathon team selected the Hanafi school as a single explicit framework for the first implementation. The school choice gives the team a consistent starting point for personal jewelry, cash aggregation and Hawl continuity. Contemporary fiat thresholds, shares, crypto and long-term debt still needed specific policy decisions. The product uses the following versioned decisions. Classical references, contemporary guidance, team selections and technical approximations each have a distinct role. [Research bibliography](#12-references)

### Policy approval and provenance

| Policy | Approval and effect |
| --- | --- |
| `hanafi-monetary-v1`, rule version `1` | On December 5, 2026, the requester authorized the limited Hanafi cash preview on behalf of the hackathon team. V1 uses 595 g of pure silver at each exact endpoint, 2.5% per confirmed lunar year, exact-date FX, and half-up presentation rounding. It supports confirmed beneficial cash ownership and specified cash exclusions. Deductions for positive debts and additional essential-needs allowances remain outside this pack. |
| `hanafi-practical-v2`, rule version `2` | The team authorized a documented practical upgrade on December 5, 2026. The main assessment and guided setup select it on supported dated inputs. It extends the monetary group, accepts evidence-backed principal, supports dated market data and bounded estimates, and distinguishes annual projections from completed-Hawl assessments. |

[`Zakat::Policy`](../../app/models/zakat/policy.rb) retains the v1 default for legacy reader and writer paths. The practical reader selects v2 for new or previously versioned assessment inputs. Saved unversioned facts require review before they can support a governed estimate. The two historical `approval_reference` strings in the policy packs identify the original approval records. Their substantive contents are consolidated here. Runtime validation checks that the provenance string is present and does not load a document from that path.

### Research-to-implementation traceability

R01–R12 identify the rules tracked in the hackathon requirements. Test links identify executable coverage or the nearest boundary test where a researched rule remains outside automation.

| Rule and rationale | Implemented treatment | Source and verification |
| --- | --- | --- |
| **R01. Cash and ownership.** Count owned lawful cash in hand or held at a bank. Visibility and family membership do not establish beneficial ownership. | Use qualifying closing cash, including reliably separable brokerage cash. Apply the confirmed share once and then subtract amounts attributable to that share that are entrusted or remaining prohibited funds. A personally assigned account with unconfirmed ownership may contribute to an explicitly conditional projection. | [Hanafi cash guidance](https://seekersguidance.org/answers/hanafi-fiqh/zakat-how-to-calculate-who-to-give/), [engine tests](../../test/models/zakat/engine_test.rb), [asset input tests](../../test/models/zakat/asset_input_test.rb) |
| **R02. Nisab and Hawl.** Compare qualifying wealth with Nisab at both endpoints. A temporary dip can preserve the Hawl when qualifying wealth continues. Complete depletion interrupts it. | The monetary threshold is **595 × dated price of one gram of pure silver**. Equality qualifies. Use a confirmed 354- or 355-day lunar period and continuity. Arithmetic Hijri suggests an anniversary that a user can correct. The first financial record is evidence of coverage only. | [Kuwaiti Fiqh Encyclopedia](https://muslim-library.com/keoj/volume/23/), [Hanafi overview](https://seekersguidance.org/answers/hanafi-fiqh/zakat-how-to-calculate-who-to-give/), [engine tests](../../test/models/zakat/engine_test.rb), [calendar tests](../../test/models/zakat/lunar_calendar_test.rb), [native dip test](../../test/integration/zakat_recalculation_test.rb) |
| **R03. Metals and alloys.** Gold and silver can qualify even as personal jewelry. Gemstones require separate treatment and personal-use stones are outside the precious-metal base. | Prefer a dated eligible resale value with provenance. Otherwise estimate ordinary predominantly precious-metal content as metal-only grams × fineness × dated pure-metal price for fineness greater than 50%. Unusual and minority-metal alloys require review or an independently established eligible value. A linked metal item suppresses its source account row while active, and an independent dated resale value applies on its own date. | [Combining metals](https://muslim-library.com/keoj/volume/23/15228/), [jewelry valuation](https://islamqa.org/hanafi/darulfiqh/156652/), [alloy guidance](https://seekersguidance.org/answers/hanafi-fiqh/is-zakat-due-on-gold-alloys-and-mixed-karat-jewelry/), [metal valuation tests](../../test/models/zakat/metal_valuation_test.rb), [practical integration tests](../../test/integration/zakat_practical_experience_test.rb) |
| **R04. Property, vehicles and equipment.** Acquisition and purpose distinguish personal use, rental, operations and resale. | Exclude confirmed personal, rental and operating asset value. Retained qualifying rent is already in cash. Include a verified native dated value for assets confirmed as held for trade. Ordinary sale of a personal home does not establish trade intent. The reader does not infer use from the account type alone. | [IIFA rental property resolution](https://iifa-aifi.org/ar/1560.html), [trade Nisab](https://dorar.net/feqhia/2178/), [engine tests](../../test/models/zakat/engine_test.rb), [practical engine tests](../../test/models/zakat/practical_engine_test.rb) |
| **R05. Newly acquired wealth.** When applicable, salary, gifts, cash inheritance and retained profit join an active monetary Hawl. | Use closing balances at the endpoints. Income, internal transfers, dividends and profit already represented in balances are counted through those balances. A retained inflow does not receive a second row or a per-transaction anniversary. | [Kuwaiti Fiqh Encyclopedia on acquired wealth](https://project.kholasah.com/book/الفقه-116?ctype=الموسوعات-25145&t=المال-المستفاد-56475), [different-school comparison](https://islamweb.net/ar/fatwa/print.php?id=246004), [cash integration tests](../../test/integration/zakat_cash_slice_test.rb) |
| **R06. Debt and receivables.** Distinguish debt owed from debt due to the user and account for actual outstanding principal. | V2 accepts substantiated eligible attributable principal, capped by native outstanding liability and ownership. For eligible long-term obligations it can estimate principal installments within one lunar year from the native schedule. It excludes interest, speculative bills, duplicate obligations and payments already settled. A confirmed collectible monetary receivable can qualify as an OtherAsset at native value. Complex strong, intermediate, weak or distressed debt and deferred receipt cases require review. | [Dar al-Ifta comparison](https://dar-alifta.org/ar/fatwa/details/15928/مذاهب-الفقهاء-في-خصم-الدين-عند-حساب-الزكاة), [long-term debt guidance](https://seekersguidance.org/answers/hanafi-fiqh/calculating-zakat-with-long-term-debts/), [allowable deductions](https://seekersguidance.org/answers/hanafi-fiqh/what-are-my-allowable-zakat-deductions/), [principal window tests](../../test/models/zakat/principal_window_test.rb), [debt validation](../../test/models/zakat/debt_input_test.rb) |
| **R07. Investments and modern instruments.** Trading holdings and income-producing shares use different bases. | Separate investment cash from holdings. Include accessible trading holdings at dated native market value. Require a sourced user-supplied qualifying proportion for long-term shares and funds, and access plus a justified ratio for retirement holdings. An estimated or carried-forward ratio marks the result estimated. Eligible verified or confirmed accessible BTC, ETH, SOL, USDC and USDT are supported under the product’s contemporary policy. Bonds, sukuk, unusual tokens and restricted or unclear interests remain review cases. | [IIFA shares](https://iifa-aifi.org/1707.html), [income-producing shares](https://iifa-aifi.org/ar/2093.html), [frozen funds](https://iifa-aifi.org/ar/2171.html), [Hanafi long-term investments](https://seekersguidance.org/answers/hanafi-fiqh/how-is-zakat-calculated-on-long-term-investments/), [NZF’s bounded proxy](https://nzf.org.uk/knowledge/zakat-on-share-investments-determining-a-proxy-for-calculation/), [Darulfiqh on Bitcoin](https://islamqa.org/hanafi/darulfiqh/156648/), [practical engine tests](../../test/models/zakat/practical_engine_test.rb) |
| **R08. Business trade goods.** Inventory for sale, qualifying business cash and receivables can qualify. Operating assets serve the business and are excluded once confirmed. | Combine supported monetary components, dated trade inventory and collectible receivables already represented in Sure. Classification and ownership apply to each item. The feature has no separate business ledger, inventory reconciliation or company payment credit. | [Trade rules](https://dorar.net/feqhia/2178/), [practical engine trade tests](../../test/models/zakat/practical_engine_test.rb) |
| **R09–R10. Crops and livestock.** Harvest and grazing require their own units, thresholds, timing and rates. | Leave agricultural and livestock classifications in review. Applying the monetary rate would misrepresent their rules. The research notes below retain the key rule boundaries for future work. | [Al-Durar al-Saniyyah encyclopedia](https://dorar.net/feqhia/), [grazing livestock](https://dorar.net/feqhia/2244/), [unsupported asset test](../../test/models/zakat/practical_engine_test.rb) |
| **R11. Capacity, intention and obligations.** Religious eligibility and intentional payment require information beyond transaction labels. Prior obligations, advance payment and valid allocations have their own conditions. | Ask for personal capacity at the relevant dates. A completed result is an assessment for that period, with payment status `not_tracked` and `confirmed_due_amount` unset. The feature does not infer payments, overdue status, or personal allowances from transactions, budgets or goals. | [Kuwaiti Fiqh Encyclopedia](https://muslim-library.com/keoj/volume/23/), [policy tests](../../test/models/zakat/policy_test.rb), [cash-slice tests](../../test/integration/zakat_cash_slice_test.rb) |
| **R12. Evidence and changes.** Historical valuation requires source dates, exchange-rate direction, and relevant saved facts. | Convert to the assessment currency with an exact stored positive finite FX rate, or a disclosed v2 preceding rate within seven days. Use dated metal values. Re-read affected native history after sync. Continued ownership and purpose can be explicitly confirmed from a selected date, while numeric estimates retain dates and provenance. | [FX tests](../../test/models/zakat/fx_reader_test.rb), [source quality tests](../../test/models/zakat/source_quality_test.rb), [native recalculation tests](../../test/integration/zakat_recalculation_test.rb) |

Research considered gold, silver, and the lower of both as possible fiat thresholds. The implemented web policy uses silver. The approximately 85 g gold convention and other weight conversions belong to the comparative research. The present policy uses the whole qualifying net base at 2.5% per lunar year after checking Nisab. The rounded threshold in the interface is never used as an intermediate calculation input.

## 3. Product and user experience

| Decision | Why and how it appears |
| --- | --- |
| A dedicated Zakat destination in the existing layout | Preview opt-in makes the new assessment discoverable beside familiar accounts and reports. The feature is separate from household metrics and uses Sure’s navigation, disclosure, form, card and button components. |
| Show a useful first estimate and make the next action prominent | The header offers **Get started**, **Continue setup** or **Refine estimate**. Existing reliable observations can support a conditional number before full setup, with compact links to the outstanding tasks. |
| Ask for context that a balance cannot describe | Shared visibility is distinct from beneficial ownership. The six setup steps are preferences, assets, metals, debts, Hawl and review. Users enter attributable shares, purposes, owned exclusions, supported valuations and confirmations in private forms. |
| Show the calculation beside the result | The dashboard shows known qualifying assets, included eligible deductions, known net qualifying wealth, the applied rate, expected annual Zakat, the date and reporting currency. When debts need review, the page explains that the deduction total reflects entries included so far. |
| Explain each source and uncertainty | Collapsed rows display the included amount. Expanded rows show the dated closing amount, observation date, ownership, classification, FX evidence and applicable method. Separate review and excluded sections explain missing and excluded items. |
| Support real dates and minimize re-entry | The assessment date can be changed without re-entering balances. A separate monthly view opens the twelve previous month-end assessments. An unverified month can show a gap or partial estimate. The monthly values represent independent annual assessments. |
| Support language and layout | English and Arabic translations cover the dashboard, forms, actions, status, and evidence. Arabic Zakat pages set language and right-to-left direction. Sure’s design-system tokens support light and dark rendering, and layout checks include desktop sidebars and a 390 px mobile viewport. |
| Keep prices usable when a provider is delayed | Current and historical gold and silver quotes display their actual quote dates. Refresh and manually sourced dated quotes are optional. Users can continue reviewing known assets when quotes are missing. |

[Dashboard and calculation breakdown](../../app/views/zakat/assessments/show.html.erb), [asset details](../../app/views/zakat/assessments/_asset_row.html.erb), [setup screens](../../app/views/zakat/setups/show.html.erb), [UI primitives](../../app/components/DS), [English copy](../../config/locales/views/zakat/experience.en.yml), [Arabic copy](../../config/locales/views/zakat/experience.ar.yml)

### Five-minute live demo

Use a separate demo family with USD reporting and preview features enabled. Pre-stage an individually assigned cash account with a **$10,000** balance before the previous month-end, a **$2,000** inflow this month, and a dated supported metal holding if you want to show jewelry. Confirm the balances are synchronized. Have the selected assessment and its monthly view open before you present. Use the current displayed Nisab if live pricing is enabled, or a clearly labeled dated offline demonstration quote. Keep the feature running during the demo so you can change a source record and show the computed result.

| Time | Live action and talking point |
| --- | --- |
| 0:00–0:35 | Open **Zakat**. Show the $12,000 known qualifying cash and the $300 annual projection when its applicable threshold is below that balance. Explain why Sure reuses the ledger and asks about personal ownership and dates. |
| 0:35–1:35 | Show the **Nisab and your lunar year** card. Explain the chosen 595 g silver threshold, 2.5% lunar-year rate, two endpoint checks, and continuity rule. Show the quote’s actual date, especially if the latest request returned a preceding market quote. |
| 1:35–2:45 | Expand an account row. Show why included wealth can differ from the raw closing amount. Open **Review assets and ownership**, then point to the debt or Hawl task. Explain the visible distinction between a projection and a completed-period assessment. |
| 2:45–4:10 | Open **View monthly estimates** and find the previous month-end at $250 before adding jewelry. Record a $2,000 outflow at that month-end in the native transaction screen, let Sure sync, then reopen the relevant dates. The month-end projection is $200 and the selected cash-only projection is $250, assuming the known Nisab remains below both bases. Use a pre-staged before and after account if the demo environment’s sync is slow. |
| 4:10–4:45 | Point to the native materialized balances, the user’s private inputs, the deterministic engine and the Rails presenter using the architecture diagram. Explain why this design produces updated historical estimates without a duplicate ledger. |
| 4:45–5:00 | Close with the verified daily and historical pricing, browser evidence, and the boundaries around complex assets, payment tracking and other schools. |

For discussion, be ready to explain why the team chose silver for this policy, why a conditional figure can be useful, how share and access differ, how the calculation avoids counting income twice, and why agricultural assets and complex contracts require separate policies. The strongest demonstration is opening a real row and tracing its displayed amount to a native balance, dated evidence and a reason.

## 4. Technical architecture

Sure is a Rails 8.1 monolith with PostgreSQL, server-rendered ERB and Hotwire, Tailwind and ViewComponent design primitives, and Sidekiq using Redis for asynchronous financial work. Financial accounts belong to families and have delegated subtypes. Family membership, a user's ownership, account shares and report inclusion are separate concepts. The existing source of dated closing balances is the native balance materializer, which handles forward manual history and reverse linked history with provider anchors. Linked history carries more valuation uncertainty than a confirmed closing observation. [Sure architecture](../llm-guides/architecture.md), [Dev Container topology](../../.devcontainer/docker-compose.yml)

The implementation has three boundaries. The reader handles authorization, dates, source quality and conversion. The engine consumes a frozen typed input and applies the selected policy without persistence, a clock or network access. The presenter formats backend values for the Rails views and rechecks visibility. The writer handles private settings only. No dependency, legacy finance calculation or native sync hook was added.

```mermaid
flowchart LR
    User["Signed-in Sure user"] --> Web["Zakat web controllers and preview gate"]
    Web --> Reader["PracticalReader and AssessmentReader"]
    Web --> Writer["InputWriter"]
    Writer --> Private["Private Zakat inputs in PostgreSQL"]
    Reader --> Private
    Reader --> Native["Authorized Sure balances, holdings, FX and sync status"]
    Reader --> Prices["MetalPrices and quote cache"]
    Prices --> Provider["MetalpriceAPI adapter"]
    Reader --> Input["Frozen AssessmentInput"]
    Input --> Engine["Deterministic Hanafi engine"]
    Engine --> Result["AssessmentResult and breakdown"]
    Result --> Presenter["Presenter and access recheck"]
    Presenter --> Dashboard["Sure dashboard, setup and monthly views"]
    Sync["Native Sure import and sync jobs"] --> Native
```

| Entry point or component | Responsibility |
| --- | --- |
| [Routes](../../config/routes.rb), [layout](../../app/views/layouts/application.html.erb), [BaseController](../../app/controllers/zakat/base_controller.rb) | Authenticated preview-gated navigation and HTTP boundaries. The base uses the family’s resolved time zone, allows assessment dates up to 30 years in the past through today, and marks responses private. |
| [AssessmentsController](../../app/controllers/zakat/assessments_controller.rb) | GET `/zakat/assessment` accepts `date` and opt-in `monthly=1`. POST `/zakat/assessment/refresh_prices` refreshes public quotes for the requested date and currency with the existing throttle. |
| [SetupsController](../../app/controllers/zakat/setups_controller.rb), [ProfilesController](../../app/controllers/zakat/profiles_controller.rb) | Dated settings and setup steps. GET and PATCH of `/zakat/setup` implement step navigation. Assessment settings are available at `/zakat/profile/edit`. |
| [AssetInputsController](../../app/controllers/zakat/asset_inputs_controller.rb), [DebtInputsController](../../app/controllers/zakat/debt_inputs_controller.rb), [MetalInputsController](../../app/controllers/zakat/metal_inputs_controller.rb) | Account-specific asset/debt updates and metal create, update and delete. Each action uses the private writer and its revision check. |
| [AssessmentReader](../../app/models/zakat/assessment_reader.rb), [PracticalReader](../../app/models/zakat/practical_reader.rb) | Read only the effective user’s historical accessible accounts, dated facts and current authorized source evidence. The practical reader uses the selected cutoff and adds newer asset paths, bounded observation reuse and shared quote lookup. |
| [BalanceObservation](../../app/models/zakat/balance_observation.rb), [SourceQuality](../../app/models/zakat/source_quality.rb), [FxReader](../../app/models/zakat/fx_reader.rb) | Choose native dated closing amounts, check sync/materialization/anchors, and read rates in the stored direction before normalizing money. |
| [Contract](../../app/models/zakat/contract.rb), [Policy](../../app/models/zakat/policy.rb), [Engine](../../app/models/zakat/engine.rb), [PracticalEngine](../../app/models/zakat/practical_engine.rb) | Typed data, versioned rules, independent arithmetic, eligibility, reason codes, groups, and a per-source breakdown. |
| [MetalValuation](../../app/models/zakat/metal_valuation.rb), [PrincipalWindow](../../app/models/zakat/principal_window.rb), [LunarCalendar](../../app/models/zakat/lunar_calendar.rb), [HawlSuggestion](../../app/models/zakat/hawl_suggestion.rb) | Narrow helpers for amount estimation, eligible scheduled principal and civil lunar date suggestions. A covered cash date with already-cached silver may inform a suggestion. The user confirms eligibility and timing. |
| [InputWriter](../../app/models/zakat/input_writer.rb), [Profile](../../app/models/zakat/profile.rb) | Private typed inputs and atomic batch writes. A row lock and input revision protect against lost updates. |
| [Presenter](../../app/models/zakat/presenter.rb), [MonthlySeries](../../app/models/zakat/monthly_series.rb) | Format display values and reasons, check coherence and current access, render action links, and request twelve independent month-end results in a common currency. |

### Source changes and data flow

```mermaid
flowchart TD
    Edit["Native transaction, import, reconciliation or valuation"] --> Job["Existing SyncJob and account or family sync"]
    Job --> History["Native holdings and dated balances"]
    Job --> Notice["Existing sync completion message"]
    Notice --> Refresh["Refresh the same Zakat date"]
    Request["Assessment date and optional monthly range"] --> Read["Read accessible closing data and private facts"]
    Refresh --> Read
    History --> Read
    Currency["Dated exchange-rate rows"] --> Read
    Metal["Public quotes with actual quote dates"] --> Read
    Read --> Verify["Check source freshness, user access and input revision"]
    Verify --> Normalize["Normalize to reporting currency and attach evidence"]
    Normalize --> Apply["Classify, apply ownership once and evaluate both Hawl endpoints"]
    Apply --> Output["Return assessment or projection and explain review items"]
```

Recalculation follows native synchronization. The Zakat reader rechecks an input revision, account set, and relevant source fingerprints around the read. The presenter suppresses the assessment if visibility or coherence changes. A generic native sync completion updates the browser with the same selected assessment context. A syncing, failed or stale component can stay unresolved while other usable v2 components support a partial estimate. No result totals are cached. Public metal quotes use a separate cache.

The discovery traced several unrelated Sure mechanisms that matter when comparing figures. Finance-report inclusion is distinct from access and ownership. Income-statement classification of investment contributions can vary with family settings, and budget exclusion behavior for one-time movements differs from transfer matching. The assistant surface has its own RubyLLM and registry paths. Zakat uses none of these mechanisms to decide religious eligibility, classify funds or include a component. [Account access](../../app/models/user.rb), [income statement query](../../app/models/income_statement/scoped_transactions_query.rb), [transaction rules](../../app/models/transaction.rb), [AI pipeline](../llm-guides/ai-pipeline.md)

## 5. Database design

The feature reuses `users`, `families`, `accounts`, `account_shares`, `balances`, `entries`, `holdings`, `securities`, `exchange_rates` and `syncs`. Native balances are dated and currency-specific with distinct closing cash and non-cash values. Entries supply source timing and provenance and can be transactions, trades or valuations. Holdings and securities distinguish exposure and can verify eligible crypto tickers. Stored FX is keyed by source currency, target currency and date. Syncs identify pending, succeeded, failed or stale materialization.

Five Zakat tables store inputs. All have a UUID primary key with `gen_random_uuid()` and required `created_at` and `updated_at` timestamps. In the tables below, all listed columns are nullable with no default unless marked required or given a default. PostgreSQL `decimal(p,s)` gives precision and scale. Source of truth is [the generated schema](../../db/schema.rb).

| Table | Required columns and defaults | Optional columns |
| --- | --- | --- |
| `zakat_profiles` | `user_id` UUID, `input_revision` bigint default 0, `setup_step` integer default 0 | `reporting_currency` varchar(3), `policy_id` varchar, `rule_version` varchar |
| `zakat_date_inputs` | `zakat_profile_id` UUID, `as_of` date, `currency` varchar(3), `capacity_status` and `continuity_status` varchar default `unknown` | `policy_id` and `rule_version` varchar, `hawl_start_on` and `lunar_anniversary_on` date, `inventory_complete` and `no_other_qualifying_debts` boolean, `confirmed_at` timestamp. Each of `gold` and `silver` has `*_price_per_gram` decimal(24,12), `*_quote_on` date, `*_quote_currency` varchar(3) and `*_quote_source` varchar(255) |
| `zakat_asset_inputs` | `zakat_profile_id` and `account_id` UUID, `as_of` date, `component_key` varchar, `classification`, `purpose` and `ownership_status` varchar default `unknown`, `currency` varchar(3), `valuation` JSONB default `{}`, `applies_forward` boolean default false | `ownership_share` decimal(9,8), `entrusted_amount`, `prohibited_remaining_amount` and `other_approved_exclusion_amount` decimal(19,4), `confirmed_at` timestamp |
| `zakat_debt_inputs` | `zakat_profile_id` and `account_id` UUID, `as_of` date, `currency` varchar(3) | `ownership_share` decimal(9,8), `remaining_attributable_principal` and `eligible_principal` decimal(19,4), `policy_id` and `rule_version` varchar, `evidence_reference` varchar(255), `confirmed_at` timestamp |
| `zakat_metal_inputs` | `zakat_profile_id` UUID, `name`, `metal` and `currency` varchar, `as_of` date, `ownership_share` decimal(9,8), `confirmed_at` timestamp | `account_id` UUID, `disposed_on` date, `grams` decimal(19,6), `purity` decimal(9,8), `resale_value` decimal(19,4), `reference` varchar |

| Table | Indexes and checks |
| --- | --- |
| Profiles | Unique `user_id`. Revision is nonnegative, setup step is 0–6, and any reporting currency is a three-letter uppercase code. |
| Date inputs | `idx_zakat_dates_profile_date` uniquely indexes profile and date. Capacity is `unknown`, `confirmed_eligible` or `confirmed_not_eligible`. Continuity is `unknown`, `confirmed_no_depletion` or `confirmed_depletion`. The Hawl dates come as a pair with anniversary after start. Each quote is entirely absent or has a positive finite price, a date on or before `as_of`, currency and source. |
| Asset inputs | `idx_zakat_assets_profile_source_date` uniquely indexes profile, account, component and date. There is an account index. Component values are `cash`, `asset_value` and `holdings`. Classification, purpose and ownership use the finite sets declared in the contract and schema. Share is 0–1. Exclusions are finite and nonnegative. The model checks their bounds against the user's share of native cash. |
| Debt inputs | `idx_zakat_debts_profile_source_date` uniquely indexes profile, account and date, with a separate account index. Share is 0–1, principal values are finite and nonnegative, and eligible principal cannot exceed remaining attributable principal. The model also checks the dated native liability ceiling. |
| Metal inputs | Separate account and profile indexes. `idx_zakat_metals_profile_account` uniquely indexes profile and account only when account is present. Metal is gold or silver. Disposal cannot predate acquisition. Share and purity are bounded to 0–1, and monetary and weight values are finite and nonnegative. The model imposes stricter input checks for positive weight and purity when supplied and requires a valid dated value or weights and fineness. |

All currency columns use uppercase three-letter database checks, with application validation against supported ISO currencies. The account subtypes and valuation keys receive additional application checks. The asset valuation JSON allows case-specific facts such as a qualifying ratio and its source, accessibility, collectibility, and metal details. It is not a stored assessment output.

The ERD shows every feature-owned column and the relevant subset of existing Sure columns. Account shares and syncs are existing behavior. The sync association is polymorphic. Dated FX is joined by date and currency rather than linked to a private user record.

```mermaid
erDiagram
    families ||--o{ users : contains
    families ||--o{ accounts : contains
    users |o--o{ accounts : owns
    users ||--o{ account_shares : receives
    accounts ||--o{ account_shares : shares
    accounts ||--o{ balances : materializes
    accounts ||--o{ entries : contains
    accounts ||--o{ holdings : contains
    securities ||--o{ holdings : identifies
    accounts ||--o{ syncs : tracks
    users ||--o| zakat_profiles : owns
    zakat_profiles ||--o{ zakat_date_inputs : confirms
    zakat_profiles ||--o{ zakat_asset_inputs : classifies
    zakat_profiles ||--o{ zakat_debt_inputs : confirms
    zakat_profiles ||--o{ zakat_metal_inputs : owns
    accounts ||--o{ zakat_asset_inputs : annotates
    accounts ||--o{ zakat_debt_inputs : annotates
    accounts |o--o{ zakat_metal_inputs : optionally_links

    families {
      uuid id PK
      string currency
    }
    users {
      uuid id PK
      uuid family_id FK
      jsonb preferences
    }
    accounts {
      uuid id PK
      uuid family_id FK
      uuid owner_id FK
      string accountable_type
      string currency
      decimal balance
      enum status
    }
    account_shares {
      uuid id PK
      uuid account_id FK
      uuid user_id FK
      string permission
      boolean include_in_finances
    }
    balances {
      uuid id PK
      uuid account_id FK
      date date
      string currency
      decimal end_balance
      decimal end_cash_balance
      decimal end_non_cash_balance
      datetime updated_at
    }
    entries {
      uuid id PK
      uuid account_id FK
      uuid entryable_id
      string entryable_type
      date date
      string currency
      decimal amount
      datetime updated_at
    }
    holdings {
      uuid id PK
      uuid account_id FK
      uuid security_id FK
      date date
      string currency
      decimal amount
    }
    securities {
      uuid id PK
      string ticker
    }
    syncs {
      uuid id PK
      uuid syncable_id
      string syncable_type
      string status
      datetime completed_at
    }
    exchange_rates {
      uuid id PK
      date date
      string from_currency
      string to_currency
      decimal rate
      datetime updated_at
    }
    zakat_profiles {
      uuid id PK
      uuid user_id FK,UK
      string reporting_currency
      string policy_id
      string rule_version
      bigint input_revision
      integer setup_step
      datetime created_at
      datetime updated_at
    }
    zakat_date_inputs {
      uuid id PK
      uuid zakat_profile_id FK
      date as_of
      string currency
      string policy_id
      string rule_version
      string capacity_status
      date hawl_start_on
      date lunar_anniversary_on
      string continuity_status
      boolean inventory_complete
      boolean no_other_qualifying_debts
      decimal gold_price_per_gram
      date gold_quote_on
      string gold_quote_currency
      string gold_quote_source
      decimal silver_price_per_gram
      date silver_quote_on
      string silver_quote_currency
      string silver_quote_source
      datetime confirmed_at
      datetime created_at
      datetime updated_at
    }
    zakat_asset_inputs {
      uuid id PK
      uuid zakat_profile_id FK
      uuid account_id FK
      date as_of
      string component_key
      string classification
      string purpose
      string ownership_status
      decimal ownership_share
      string currency
      decimal entrusted_amount
      decimal prohibited_remaining_amount
      decimal other_approved_exclusion_amount
      jsonb valuation
      boolean applies_forward
      datetime confirmed_at
      datetime created_at
      datetime updated_at
    }
    zakat_debt_inputs {
      uuid id PK
      uuid zakat_profile_id FK
      uuid account_id FK
      date as_of
      string currency
      decimal ownership_share
      decimal remaining_attributable_principal
      decimal eligible_principal
      string policy_id
      string rule_version
      string evidence_reference
      datetime confirmed_at
      datetime created_at
      datetime updated_at
    }
    zakat_metal_inputs {
      uuid id PK
      uuid zakat_profile_id FK
      uuid account_id FK
      string name
      string metal
      date as_of
      date disposed_on
      decimal grams
      decimal purity
      decimal ownership_share
      string currency
      decimal resale_value
      string reference
      datetime confirmed_at
      datetime created_at
      datetime updated_at
    }
```

The first migration created the profile, date, asset and debt tables. The second added the metal table, progress counter, JSON valuation and continuation fields, and the expanded component constraint. Both are additive to the native financial schema. [Initial migration](../../db/migrate/20261205020000_create_zakat_inputs.rb), [practical migration](../../db/migrate/20261205030000_extend_zakat_practical_inputs.rb)

Deleting a user or profile cascades to its private inputs through database constraints. Deleting an account cascades to related asset, debt and linked metal inputs. A formerly shared account may leave private annotations stored, but revoked account data drops out of reads and writes. Historical results are calculated on demand. Retaining dated inputs allows an assessment to be recomputed with newly synchronized source data without creating a parallel portfolio, immutable result snapshots, a payment history or an obligation register. [Lifecycle test](../../test/integration/zakat_lifecycle_test.rb), [authorization tests](../../test/integration/zakat_authorization_test.rb)

## 6. Calculation engine

### Input and result contract

The reader supplies a versioned `AssessmentInput` with requested and effective dates, the observed timestamp and time zone, ISO currency, policy ID and rule version, input revision, eligibility, dated threshold facts, source items and liabilities, coverage, and synchronization evidence. The breakdown keeps authorized source identity and component, source observation date and amount, FX direction and row, normalized amount, ownership, classification, evidence and issue state. The start snapshot is used when the reader has corresponding dated settings. Values are finite decimals and dates are validated before arithmetic. An unknown amount is represented by `nil`, an actual zero by a decimal zero. [Typed contract](../../app/models/zakat/contract.rb)

The engine returns monetary groups and per-item decisions with included amounts, reasons, and evidence. The result carries known gross, included deductions, known net, Nisab, the rate, estimated amount, eligibility status, result kind, coverage, and payment fields. `confirmed_due_amount` is unset and `payment_status` is `not_tracked`. The presenter rounds using the selected policy only at the currency display boundary.

### Formula and decisions

1. Select each authorized closing component on the cutoff. V2 can use a preceding same-currency balance within 31 days with its real date and appropriate freshness evidence. A recent non-investment account cache within seven days is available only for the current date and is estimated. Pending, failed, stale, or known unreliable upstream FX can make a component unusable. An unreliable investment cash split stays in review.
2. Normalize each usable source amount and the applicable owned exclusions into the reporting currency. Use identity only when source and reporting currencies match. FX for different currencies requires a positive finite stored rate in the correct direction. V2 can use a preceding rate up to seven days old and discloses the date. An approved supported observation and a usable final FX rate are separate requirements.
3. Verify classification, ownership and supporting facts. The engine uses the component identity and rejects duplicate source components or obligations. The user’s beneficial share is applied once. Exclusions are already attributable to that share. An eligible investment proportion applies to the qualifying component. A confirmed third-party row can be excluded without requiring its value for the base.
4. Include only eligible attributable debt. Apply the observed outstanding ceiling and dated evidence. Scheduled principal estimates cover payments from the assessment date through the civil lunar anniversary one year later, capped by observed remaining principal and ownership. The estimate assumes the scheduled installments have yet to be paid. A positive outstanding debt with a matured or unusable schedule remains in review.
5. Determine net qualifying wealth and compare it with silver Nisab. For a completed-Hawl assessment, confirm the start and end threshold, eligibility at both dates, relevant inventories, and continuity. Check that the source read is coherent and the group has no unresolved material or estimated qualification. Incomplete evidence can yield an annual projection from known qualifying net wealth. If the known subset is below an available threshold, its projected amount may be zero while unresolved assets remain visible.
6. Apply 2.5% to the full qualifying net base on the applicable path. Preserve exact values until half-up currency-precision formatting.

```text
Normalized amount = source closing amount × dated FX rate
Qualifying asset component = (normalized amount × beneficial share − owned exclusions) × qualifying proportion
Known gross = sum of included qualifying asset components
Included debt = sum of validated deductions after conversion
Known net = max(known gross − included debt, 0)
Nisab at date = 595 × normalized pure silver price per gram at date
Eligible completed-Hawl estimate = known net × 0.025
Annual projection = known net × 0.025, conditional on unresolved rules and evidence
```

The qualifying proportion defaults to one for a supported component that does not require a separate qualifying ratio. Completed results can also report that eligibility failed or wealth was below Nisab. For partial results, the engine can show zero for a confirmed ineligible endpoint or a known subset below an available threshold. Unresolved deductions and missing assets are still listed for review. A blocked result displays the reason and any available supporting information.

```mermaid
flowchart TD
    Input["Dated, authorized assessment input"] --> Valid{"Coherent read and supported policy?"}
    Valid -- No --> Blocked["Additional information or review"]
    Valid -- Yes --> Qualify["Classify and normalize qualifying components"]
    Qualify --> Net["Apply owned exclusions and eligible principal"]
    Net --> Facts{"Both endpoints and Hawl evidence complete?"}
    Facts -- No --> Known{"Usable known asset subtotal?"}
    Known -- No --> Blocked
    Known -- Yes --> Projection["Conditional annual projection on the known subset"]
    Facts -- Yes --> Eligible{"Capacity, continuity and Nisab qualify?"}
    Eligible -- No --> Zero["Zero under the confirmed decision"]
    Eligible -- Yes --> Anniversary{"Lunar anniversary reached?"}
    Anniversary -- No --> InProgress["Hawl in progress with a projection"]
    Anniversary -- Yes --> Result["2.5% of qualified net wealth"]
```

V1 caps a past-due view at the confirmed anniversary because it reads anniversary evidence. V2 reads the selected date, including a month-end after an earlier anniversary. The inherited completed-period check still requires the applicable anniversary cutoff. A v2 date after that anniversary can therefore show a projection until the user selects the relevant completed-period date. The Hawl suggestion separately checks the first 24 available dates of personally assigned, same-currency depository history against cached silver prices. It gives a candidate date to confirm. The civil calendar uses its 30-year arithmetic cycle and clamps the final day when necessary. [Assessment date tests](../../test/models/zakat/assessment_date_test.rb), [calendar implementation](../../app/models/zakat/lunar_calendar.rb), [published arithmetic reference](https://github.com/fitnr/convertdate/blob/master/src/convertdate/islamic.py)

### Worked examples

All amounts below are illustrative USD results with dated reliable observations unless the row states that evidence is incomplete.

| Scenario | Amount and explanation |
| --- | --- |
| Cash and Nisab | $12,000 known qualifying cash and illustrative silver at $10/g give Nisab $5,950. With confirmed completed conditions, the assessment is $300. At exactly $5,950, it is $148.75. |
| Joint ownership and exclusion | 40% of a $20,000 shared account is $8,000. Subtract $1,000 of confirmed entrusted funds already attributable to the user to get $7,000. At qualifying endpoints, that component contributes $175. |
| Debt and eligibility | With $20,000 of qualifying assets and $5,000 of confirmed eligible deductions, net wealth is $15,000 and the result is $375 when the other conditions hold. If the only $12,000 depends on the same deduction and Nisab is $8,000, the $7,000 net is below Nisab. |
| Jewelry | 20 g of 18-karat gold at an illustrative $50/g gives estimated scrap value of 20 × 0.75 × $50 = $750. Adding it to $12,000 of qualifying cash gives $318.75 as the annual projection. |
| Investment composition | $20,000 of accessible trading holdings adds $20,000 to the base. A long-term holding with a documented $6,000 share of qualifying assets adds $6,000, giving $150 if the $6,000 qualifies at the applicable endpoints. Brokerage cash is a separate component. |
| Temporary dip and incomplete evidence | Beginning and ending balances of $10,000 with an interim dip to $4,000 can retain a confirmed Hawl when there is no depletion and both thresholds are met. Unknown continuity with $10,000 known and no blocking current threshold can show a $250 conditional projection. |
| Precision | The exact result of $10,000.20 × 0.025 is $250.005. V1 and v2 display $250.01 in USD. |

## 7. MetalpriceAPI integration

MetalpriceAPI provides both metals in one currency-based request and serves current and historical dates through the same response structure. This lets the dashboard retrieve Nisab prices without asking users to research every quote. The concrete adapter uses Sure’s provider response contract and existing Faraday dependency. [Provider implementation](../../app/models/provider/metalprice_api.rb), [provider documentation](https://metalpriceapi.com/documentation)

| Concern | Implementation |
| --- | --- |
| Endpoints and authentication | Server-only `GET /v1/latest` for today, or `GET /v1/YYYY-MM-DD` for an earlier date. The request supplies the reporting currency as `base`, fixed symbols `XAU,XAG`, and the server key in the `X-API-KEY` header. |
| Units and quote dates | The API supplies troy ounces per one base-currency unit. Currency per gram is **1 ÷ rate ÷ 31.1034768**. The adapter validates success, base, a numeric timestamp, positive usable rates and a date within the requested seven-day window. The UTC source quote day is retained even if it precedes the assessment. |
| Quote cache | Rails cache retains public quotes by currency and observation date for up to 400 days. A null Rails cache uses process-local memory. With configured shared caching, workers reuse the same public quotes. A normal complete result is checked again after four hours for today and thirty days for historical requests. Within one assessment, date and currency results are reused. |
| Recent quotes, errors and partial responses | Use a valid preceding cached quote up to seven days old with its actual date. Partial refreshes retain an independently valid cached quote for the other metal. A dated user quote with source and usable FX takes precedence for that metal; its optional fallback form is in **Assessment settings**. Missing prices leave Nisab unresolved and qualifying known amounts visible where possible. |
| Timeouts and quota | Two-second connection timeout, four-second response timeout, and at most one transient retry. A 30-second per-date and currency throttle also covers refresh. Ordinary failed or partial checks wait ten minutes before the next automatic attempt. HTTP 429 and recognized quota codes trigger a fifteen-minute provider cooldown. Monthly views use cached prices only. |
| Diagnostics | Errors are sanitized. The diagnostic capture records provider, date, currency and a coarse failure code without the credential or response body. |

[Cache behavior](../../app/models/zakat/metal_prices.rb), [reader’s dated quote selection](../../app/models/zakat/practical_reader.rb), [administrator configuration](#10-installation-and-configuration)

### Live USD verification

On December 5, 2026, the existing adapter authenticated from a Docker Dev Container with a saved, ignored local credential. The two requests returned HTTP 200. Price-per-gram calculations were independently checked against the live reciprocal troy-ounce rates. Immediate rereads used the cache. A separate authenticated Rails dashboard check seeded the verified public quotes into its isolated cache and asserted the display of both prices, dates, source and the calculated silver Nisab.

| Requested date and endpoint | Actual quote date | Gold USD/g | Silver USD/g | Displayed Nisab USD |
| --- | --- | ---: | ---: | ---: |
| Dec 5, 2026, latest | Dec 4, 2026 | 122.0154 | 1.4894 | 886.19 |
| Dec 3, 2026, historical | Dec 3, 2026 | 119.8806 | 1.4693 | 874.22 |

The verified account was on the Free plan and reported **2 of 100** monthly requests used and **98** remaining. This was a point-in-time measurement. Live coverage established USD, one historical date and the latest response. Other currencies, older-date entitlements, paid plans and live quota-exhaustion behavior remain unverified. The listed rates and grades of delay vary by plan. [Provider plan and usage documentation](https://metalpriceapi.com/documentation#usage), [pricing](https://metalpriceapi.com/pricing)

## 8. Security and privacy

- **Access and scope.** The existing session supplies `Current.user` and `Current.family`. The preview setting gates the UI and the routes. The reader and writer scope account lookup to the effective user’s family and account access, and recheck ownership separately. Tampered or revoked account IDs cannot grant access. Guest accounts cannot write metadata. Private assessments remain individual when the user shares a family. [Authorization tests](../../test/integration/zakat_authorization_test.rb), [base controller](../../app/controllers/zakat/base_controller.rb)
- **Input and concurrency control.** Forms submit explicit allowlisted fields under `zakat`. Parsers and model validations constrain dates, supported currency, classifications, share, quantities and finite monetary bounds. The writer chooses the policy for the path, loads permitted accounts, locks the profile inside a transaction and rejects stale revisions. A bulk edit succeeds atomically. Derived totals are server-owned. [Writer](../../app/models/zakat/input_writer.rb), [writer tests](../../test/models/zakat/input_writer_test.rb)
- **Delivery and logging.** Responses carry `Cache-Control: no-store` and the dashboard opts out of Turbo page caching. Form parameters are filtered through the `zakat` envelope, validation messages summarize safe field labels, and private requests silence debug SQL bind output. Zakat skips inherited family auto-sync and daily web usage capture on these routes. Native sync messages remain generic. [Parameter filter](../../config/initializers/filter_parameter_logging.rb), [base controller](../../app/controllers/zakat/base_controller.rb), [preservation tests](../../test/integration/zakat_preservation_test.rb)
- **Provider boundary.** The server sends only the base currency, the fixed pair of public metal symbols, the requested date where applicable, and the authentication header to MetalpriceAPI. User identities, accounts, balances, holdings, quantities, tax treatment and confirmation notes stay in Sure. Cache keys and values contain quote data only. The feature has no public Zakat API, AI decision, MCP export, or external Zakat payload.
- **Secret handling.** Keep the key outside source control in the secret environment or ignored local configuration. The dashboard presents plain-language administrator guidance and the optional manual quote path. Use fake provider tokens for automated tests. [Administrator configuration](#10-installation-and-configuration)
- **Access after changes.** Profile and account deletion cascade to linked private inputs. Current visibility and revision checks protect the displayed totals and explanations, including after sharing is revoked between reading and rendering. [Lifecycle verification](../../test/integration/zakat_lifecycle_test.rb), [presenter test](../../test/models/zakat/presenter_test.rb)

## 9. Testing and quality assurance

### Baseline and method

Discovery at `fc0565524` was largely source-based. The inventory counted 1,409 Rails test files, including 94 system files, 36 API documentation spec files and 15 Node test files. One Windows CRLF baseline command ran 323 Node tests with **305 passing and 18 failing**. All 18 failures reproduced in `web_push_controller_test.mjs`. Its import-stripping expression expected LF, leaving an import in its VM context for the Windows checkout. That diagnosis explains the environment-specific syntax failure. The historical report of 323 passes came from a separate context without an attached run log. No executable full Rails, browser or encryption baseline was recorded during discovery.

The team retained three workstreams under the same data contract and baseline. Product owned the user flow and web checks. Rules owned the policy, decimal calculation and hand-computed examples. Technical integration owned the schema, read/write boundaries, native history and regression evidence. Test-driven work used focused failing tests, the implementation change, and targeted reruns where observed. That describes the evidence available for specific changes, including the ownership and partial-price refresh defects, and does not imply an observed RED/GREEN trace for every historical commit.

### Coverage by layer

| Layer | Evidence in the repository |
| --- | --- |
| Pure rule and data tests | [Zakat model tests](../../test/models/zakat) cover thresholds at equality, ownership and exclusions, valid versus future FX, duplicate obligations, timely debt components, metal purity/resale, lunar rounding, disclosure, monthly series and partial results. |
| Controller and privacy tests | [Zakat controller tests](../../test/controllers/zakat), [authorization](../../test/integration/zakat_authorization_test.rb), [lifecycle](../../test/integration/zakat_lifecycle_test.rb) and [preservation](../../test/integration/zakat_preservation_test.rb) cover auth/gating, forged IDs, read-only financial state, request filters and deletion. |
| Native history integration | [Recalculation tests](../../test/integration/zakat_recalculation_test.rb) publish a real CSV through the native import workflow and exercise backdated transaction create, amount edit, date move, deletion and opening/reconciled balance history. The jobs materialize Sure rows before the assessment is read. [Practical experience tests](../../test/integration/zakat_practical_experience_test.rb) check revised month-end projections and private confirmations. |
| System and presentation | [Chromium system tests](../../test/system/zakat_assessment_test.rb) exercise settings, dated quote saving, the selected date after native sync completion, and a narrow setup flow. The sync test delivers a captured native Turbo stream message from the test Cable adapter. That establishes browser behavior with the real message and leaves production transport as a separate check. |
| Provider | [Nine WebMock tests](../../test/models/zakat/metal_prices_test.rb) cover latest/history, numeric response normalization, preceding date, invalid and future quote rejection, partial response preservation, missing key, retry and quota cooldown. [Live USD results](#live-usd-verification) were checked separately using actual provider credentials. |

### Observed runs and remaining gates

| Run or check | Actual result |
| --- | --- |
| Earlier reported CI | The team supplied `6d063f1` as the previous successful workflow revision. At `1dfb3396c`, supplied logs recorded two failing unit-shard tests and one failing system-shard test. The test setup fixes materialized mapped CSV rows before publication, supplied the required nested transaction payload, and used a Selenium date value of type `Date`. These observations are historical and separate from a current full CI result. |
| Practical upgrade focused Rails run | **94 tests / 541 assertions**, zero failures, errors or skips, using isolated PostgreSQL and Redis. This included native history, monthly recalculation, authorization, and Arabic rendering. |
| Practical upgrade browser and migration checks | Three checked-in Chromium system tests plus one separate desktop/mobile, dark mode and Arabic render check passed with **45 assertions** total. PostgreSQL 18 applied, reverted and reapplied the practical migration against the pre-upgrade schema. Generated Zakat definitions matched the updated schema snapshot. |
| Practical upgrade static checks | RuboCop reported zero offenses across **42 Ruby files**. ERB lint passed **11 Zakat templates** after normalizing Windows checkout line endings. An earlier ERB run reported a BetterHtml offset exception with CRLF templates. |
| Dashboard polish candidate | **22 checked-in focused Rails and system tests** passed. A separate render check passed **13 assertions** after correcting its multiline text matcher and verified desktop, 390 px dark Arabic and disclosure behavior. The two changed templates passed ERB lint and the changed presenter and test passed RuboCop. |
| Live pricing and authenticated dashboard | Two live USD requests returned HTTP 200. Conversion, quote dates and cache reuse were checked. The isolated dashboard test rendered the captured prices through the existing endpoint and automatic Nisab calculation with **33 assertions**, zero failures. |
| Full release gate | A new full Rails, system, API documentation, Node, encryption, dependency and security sweep has not been established for the current candidate. Live quotes outside the two USD requests, real user account histories, and deployment-specific authorization/caching behavior require further environment coverage. |

For release, keep focused results separate from full suites and CI. Record the exact candidate SHA, runtime versions, isolated target details, seed, counts and known failures. The existing PR workflow calls the reusable CI workflow with Ruby unit and system shards, API document specs, lint, security/dependency scans and an encryption-targeted run. Review individual shard output as well as aggregate checks. Local ERB lint and the Node baseline command are separate evidence. [Testing guide](../llm-guides/testing.md), [pre-PR checklist](../llm-guides/development.md#before-opening-a-pull-request), [PR workflow](../../.github/workflows/pr.yml), [CI workflow](../../.github/workflows/ci.yml)

## 10. Installation and configuration

### Prerequisites and startup

Use Git, Docker Desktop or a compatible Docker Engine with Compose, and the repository’s Dev Container. The checkout pins Ruby **3.4.13**, Bundler **2.6.7** and Rails **8.1**. The Dev Container mounts the checkout at `/workspace` and supplies PostgreSQL 18 with pgvector, Redis and Chromium. Its post-create hook runs `bundle install` and `npm install`. [Ruby pin](../../.ruby-version), [Gemfile lock](../../Gemfile.lock), [Dev Container](../../.devcontainer/devcontainer.json), [Compose](../../.devcontainer/docker-compose.yml)

1. Check out `feature/zakat` in the hackathon fork. Keep your working tree changes safe when switching branches.
2. Open the repo in the Dev Container or use its Compose file from the repo root. A provisioned development instance should retain its existing database and configuration.
3. With the development database selected and its data backed up as appropriate, apply the pending migrations. The feature migrations are `20261205020000` and `20261205030000`. For a clean disposable test database, follow the separate test preparation workflow.
4. Run the development processes, sign in at `http://localhost:3000`, then enable **Preview features** under **Settings → Preferences** and open **Zakat**. Use a synthetic family for demonstrations.

```powershell
docker compose -p sure_devcontainer -f .devcontainer/docker-compose.yml up -d --build app
docker compose -p sure_devcontainer -f .devcontainer/docker-compose.yml exec app bundle check
docker compose -p sure_devcontainer -f .devcontainer/docker-compose.yml exec app bin/rails db:migrate
docker compose -p sure_devcontainer -f .devcontainer/docker-compose.yml exec app bin/dev
```

If dependencies are missing, use the Dev Container’s post-create hook or run `bundle install` and `npm install` inside the app container. `bin/dev` starts Rails, the Sidekiq worker and the Tailwind watcher. Use an available published port if 3000 is already occupied. The development guide specifies when to use initialization commands. [Development guide](../llm-guides/development.md), [Procfile](../../Procfile.dev)

### Administrator configuration for metal prices

Set `METALPRICE_API_KEY` in the Rails server environment or the repo root’s ignored `.env.local`. In the standard Dev Container the repo root is mounted at `/workspace`, so the development Rails Dotenv loader reads `/workspace/.env.local`. Start a fresh Rails process after changes to its environment. For a separately deployed instance, use its server-side secret mechanism and inject the key into the web process environment. Keep values out of container images, logs, browser code and Git. Verify key presence with a boolean check and verify a quote with a dated request. The account needs a subscription that supports its requested currencies and dates. [Provider documentation](https://metalpriceapi.com/documentation), [verified Free plan behavior](#live-usd-verification)

### Focused tests

Run inside the Dev Container. Verify the effective database host/name and Redis target before using preparation commands. In this repo `POSTGRES_DB` can override the database name for every Rails environment. Use a disposable test database with synthetic fixtures and leave the live API key unset in automated tests.

```bash
RAILS_ENV=test bin/rails test:prepare
RAILS_ENV=test bin/rails test test/models/zakat test/controllers/zakat test/integration/zakat*_test.rb
RAILS_ENV=test DISABLE_PARALLELIZATION=true bin/rails test test/system/zakat_assessment_test.rb
bundle exec ruby test/models/zakat/metal_prices_test.rb
```

The system driver uses the Dev Container’s `SELENIUM_REMOTE_URL`. Compile Tailwind with `bin/rails tailwindcss:build` in that environment if the test stylesheet is missing. For the full pre-PR gate, run the project’s Rails and applicable system suites, Ruby/ERB lint, Biome and Brakeman, and verify the CI workflow and dependency scans. [Testing guide](../llm-guides/testing.md), [pre-PR checklist](../llm-guides/development.md#before-opening-a-pull-request)

| Symptom | Check or action |
| --- | --- |
| Zakat is missing from navigation | Confirm the effective user is signed in and Preview features is on. The direct signed-in route is `/zakat/assessment`. |
| A Zakat table or column is missing | Check the selected database, then apply the two feature migrations in order through Rails. The upgrade adds the fifth table, valuation fields and setup progress. |
| Automatic prices are missing | In the container, check that `.env.local` is at `/workspace/.env.local`, then verify the presence of the key in a fresh Rails process without printing its value. Check provider access, plan, quote date and quota. Refresh after the throttle, or enter a dated optional quote in Assessment settings. |
| The dashboard shows a projection or leaves items in review | Check both Hawl endpoint dates, qualifying wealth and debt inventories, asset ownership/purpose, FX and quote evidence. Sync affected source records and re-open the date. Older or unresolved facts may still support only a projection. |
| Historical edits are missing | Confirm that the native transaction or import jobs completed and the selected date includes the change. A linked account’s reverse history depends on provider evidence. Revisit the specific month-end to fetch a missing quote. |
| Windows JavaScript test or ERB lint fails with syntax/offset errors | Compare worktree line endings with the repository. Reproduce in the provisioned Unix Dev Container with LF before attributing the result to Zakat. Preserve evidence of the Windows run. |

## 11. Limitations and future work

### Research, planning and shipped behavior

| Earlier expectation | Current disposition |
| --- | --- |
| FR-01–09 and AC-01–08 required a real cash slice, account ownership, dated evidence, reasoned output, safe writes and native historical recalculation. | The integrated flow is implemented. Targeted evidence is available. Exact-revision full CI and wider regression, encryption and privacy checks remain release gates. |
| FR-10 initially deferred precise metals, trade holdings and property for resale for separate approval. | V2 supports scoped categories with dated evidence. Predominance and purity estimates have a bounded role. General alloy adjudication, intangible property and unconfirmed intent stay in review. |
| FR-11 treated monthly results and automatic Hawl discovery as separate enhancements. | Twelve monthly views are shipped. A limited cash/quote heuristic suggests dates with user confirmation. Daily automated continuity or authoritative first-attainment discovery is outside scope. |
| FR-12 proposed versioned confirmed assessments, edits and linked intentional payments. | The shipped system keeps versioned policy metadata and date-effective inputs, and recomputes a live estimate. It has no confirmed-assessment or payment allocation table. Prior obligations and legally valid payment allocation require a separate design. |
| FR-13 proposed a general off-platform inventory. | The practical feature supports standalone or linked precious metal only. Other monetary and trade values use existing Sure account records. |
| FR-14 and AC-09 made complex categories conditional. | The practical policy includes a limited set of verified crypto and evidence-backed long-term holdings and collectible receivables. Structured bonds and sukuk, unusual tokens, inaccessible retirement rights, complex receivable histories, crop and herd schedules, and general operating/business reconciliation stay in review. |
| The initial cash preview required exact dates, manual quotes, and no positive debt deduction. | V1 retains its strict path. V2 distinguishes exact from preceding evidence, adds public metal-price calls and manual fallbacks, allows confirmed qualifying principal, and treats specified schedule-based values as estimates. The provider call is an intentional change from the original no-outbound-provider discovery plan. |
| The research explored several possible asset values, thresholds and rent timing rules. | The implementation uses the team-approved silver convention and live aggregate endpoint approach. It tracks retained rent through cash. Detailed rent contract timing, unresolved essential-needs allowances, company-paid Zakat and general in-kind rules remain separate research questions. |
| The discovery considered a goal, reminders, exports, comparisons across schools, and AI-assisted classification. | They remain potential product work. Goal allocations continue to follow native finance meaning. Religious classification is policy and user evidence driven. |

### Retained research for categories outside automation

- **Agriculture.** The research reviewed Abu Hanifa’s view without a five-wasq threshold and a different view among his two disciples that applies it. Five wasqs are 300 saʿ, a volume measure. The illustrative irrigation rates were 10% for natural irrigation, 5% for costly irrigation and 7.5% for an applicable equal combination. Harvest/maturity, crop scope, land use, measurement and potential deductions require their own rules and evidence. An annual monetary Hawl cannot substitute for those dates. [Al-Durar al-Saniyyah reference](https://dorar.net/feqhia/)
- **Livestock.** Research starts from grazing, purpose and species-specific in-kind schedules. Mixed herds, ownership changes, fodder, breeding, working animals, grazing horses and resale inventory require specialist validation. [Grazing and livestock research](https://dorar.net/feqhia/2244/)
- **Delayed and overlapping obligations.** The research distinguishes strong monetary or trade receivables, intermediate personal-sale proceeds and weaker claims such as deferred dowry. Recovery timing, arrears, previous Zakat, and partial repayment affect the treatment. Advance payment, minors’ eligibility and intention are likewise separate decisions. A cash transfer or charity label provides insufficient evidence of a Zakat payment on a particular period. [Kuwaiti Fiqh Encyclopedia](https://muslim-library.com/keoj/volume/23/), [Dar al-Ifta on debts](https://dar-alifta.org/ar/fatwa/details/15928/مذاهب-الفقهاء-في-خصم-الدين-عند-حساب-الزكاة)

The following simplified livestock schedules were research inputs. They remain outside the calculator and need Hanafi-specific validation, particularly the cattle figures between 40 and 60 and the camel rules above 120.

| Species | Introductory schedule reviewed |
| --- | --- |
| Sheep and goats | Below 40, none. 40–120, one sheep. 121–200, two. 201–399, three. From 400, one per 100. |
| Cattle | Below 30, none. 30–39, one yearling. 40–59, two-year-old subject to Hanafi details. The basic combined schedule reviewed was 60–69, two yearlings. 70–79, one of each. 80–89, two two-year-olds. 90–99, three yearlings. 100–109, two yearlings and a two-year-old. Higher counts use applicable combinations of 30 and 40. |
| Camels | Below 5, none. 5–9, 10–14, 15–19 and 20–24 require one through four sheep respectively in the basic schedule. 25–35, one bint makhad. 36–45, one bint labun. 46–60, one hiqqah. 61–75, one jadhaʿah. 76–90, two bint labun. 91–120, two hiqqah. The Hanafi schedule above 120 needs separate review. |

Future work should start with a separately reviewed versioned policy, eligibility and evidence rules, examples checked by a qualified reviewer, and an explicit coverage matrix. To add a school, define its own rules for grouping, threshold, timing, deductions and excluded classes before enabling it. More complete historical coverage, date-effective rules, confirmed obligation revisions and explicit payment allocation would require their own lifecycle and privacy design. Alternative quote providers or cache changes should be validated against plan coverage, precision and date behavior before changing the current integration.

## 12. References

### Islamic jurisprudence and approved research sources

- Kuwaiti Ministry of Awqaf comparative encyclopedia. [Volume 23](https://muslim-library.com/keoj/volume/23/), [combination of gold and silver](https://muslim-library.com/keoj/volume/23/15228/), [newly acquired wealth](https://project.kholasah.com/book/الفقه-116?ctype=الموسوعات-25145&t=المال-المستفاد-56475)
- International Islamic Fiqh Academy resolutions. [Rental properties](https://iifa-aifi.org/ar/1560.html), [Zakat on company shares](https://iifa-aifi.org/1707.html), [income-producing shares](https://iifa-aifi.org/ar/2093.html), [frozen funds](https://iifa-aifi.org/ar/2171.html)
- Comparative rules about debt, trade and livestock. [Egypt’s Dar al-Ifta on debt deductions](https://dar-alifta.org/ar/fatwa/details/15928/مذاهب-الفقهاء-في-خصم-الدين-عند-حساب-الزكاة), [Al-Durar al-Saniyyah encyclopedia](https://dorar.net/feqhia/), [trade Nisab](https://dorar.net/feqhia/2178/), [grazing livestock](https://dorar.net/feqhia/2244/), [Maliki comparison for salary](https://islamweb.net/ar/fatwa/print.php?id=246004)
- Hanafi explanations and practical limits. [General Zakat calculation](https://seekersguidance.org/answers/hanafi-fiqh/zakat-how-to-calculate-who-to-give/), [allowable deductions](https://seekersguidance.org/answers/hanafi-fiqh/what-are-my-allowable-zakat-deductions/), [long-term debts](https://seekersguidance.org/answers/hanafi-fiqh/calculating-zakat-with-long-term-debts/), [gold alloys](https://seekersguidance.org/answers/hanafi-fiqh/is-zakat-due-on-gold-alloys-and-mixed-karat-jewelry/), [long-term investments](https://seekersguidance.org/answers/hanafi-fiqh/how-is-zakat-calculated-on-long-term-investments/)
- Contemporary valuation and instruments. [Darulfiqh jewelry valuation](https://islamqa.org/hanafi/darulfiqh/156652/), [Darulfiqh on Bitcoin](https://islamqa.org/hanafi/darulfiqh/156648/), [National Zakat Foundation listed-equity proxy and its scope](https://nzf.org.uk/knowledge/zakat-on-share-investments-determining-a-proxy-for-calculation/)

### Product and technical references

- Product discovery used the [hackathon fork](https://github.com/souadquzmar/sure), [Sure live demo](https://app.sure.am/), [official repository](https://github.com/we-promise/sure), [onboarding guide](https://github.com/we-promise/sure/blob/main/docs/onboarding/guide.md), [official releases](https://github.com/we-promise/sure/releases), [transactions documentation](https://github.com/we-promise/sure/blob/main/docs/api/transactions.md), and [portfolio development discussion](https://github.com/we-promise/sure/issues/4748). Observations from a demo screen are product research evidence. The current branch’s code and test results establish shipped behavior.
- The repository’s [architecture](../llm-guides/architecture.md), [design system](../llm-guides/design-system.md), [UI conventions](../llm-guides/ui.md), [preview-gate guide](../llm-guides/gating-a-preview-feature.md), [development and verification](../llm-guides/development.md), [testing](../llm-guides/testing.md) and [schema](../../db/schema.rb) provide the underlying technical conventions.
- Provider [API documentation](https://metalpriceapi.com/documentation) and [plan listings](https://metalpriceapi.com/pricing) explain authentication, availability, units and quota. The [convertdate arithmetic Islamic calendar formulas](https://github.com/fitnr/convertdate/blob/master/src/convertdate/islamic.py) were used as a technical comparison for civil date suggestions.
