require "minitest/autorun"
require "active_support/all"
require "mocha/minitest"
require "webmock/minitest"

module Zakat; end

unless defined?(Rails) && Rails.respond_to?(:application)
  require_relative "../../app/models/zakat/contract"
  require_relative "../../app/models/zakat/reason_codes"
  require_relative "../../app/models/zakat/policy"
  require_relative "../../app/models/zakat/engine"
  require_relative "../../app/models/zakat/practical_engine"
  require_relative "../../app/models/zakat/metal_valuation"
  require_relative "../../app/models/zakat/lunar_calendar"
  require_relative "../../app/models/zakat/balance_observation"
  require_relative "../../app/models/zakat/principal_window"
end

module ZakatUnitData
  C = Zakat::Contract

  def decimal(value)
    BigDecimal(value.to_s)
  end

  def cash(amount = "12000", key: "cash", date: Date.new(2026, 12, 1))
    fx = C::FxEvidence.new(kind: :identity, rate: decimal(1), quoted_on: date, requested_on: date,
      from: "USD", to: "USD", row_id: nil, source: "same_currency", validation: :valid)
    evidence = C::Evidence.new(kind: :user_confirmation, source_key: key, effective_on: date,
      observed_at: date.to_time, reference: "Confirmed inventory")
    C::Item.new(source_key: key, component_key: "cash", source_type: "Depository", as_of: date,
      source_observed_on: date, source_updated_at: date.to_time, source_amount: decimal(amount), original_currency: "USD",
      normalized_amount: decimal(amount), ownership_share: decimal(1),
      confirmed_owned_exclusions: C::EXCLUSIONS.transform_values { decimal(0) },
      normalized_owned_exclusions: C::EXCLUSIONS.transform_values { decimal(0) }, classification: "monetary_cash",
      purpose: "owned_savings", ownership_state: "confirmed", fx: fx, evidence: [ evidence ], data_state: :usable, issues: [])
  end

  def practical_input(items: [ cash ], liabilities: [], threshold: true)
    date = Date.new(2026, 12, 1)
    policy = Zakat::Policy.practical
    fx = cash.fx
    quote = C::MetalQuote.new(metal: :silver, price_per_gram: decimal(1), currency: "USD", quoted_on: date,
      normalized_price_per_gram: decimal(1), fx: fx, evidence: cash.evidence, data_state: :usable)
    C::AssessmentInput.new(contract_version: 1, requested_date: date, assessment_date: date, observed_at: date.to_time,
      timezone: "UTC", currency: "USD", policy_id: policy.id, rule_version: policy.version, policy: policy,
      eligibility: C::Eligibility.new(capacity: "unknown", hawl_start: nil, lunar_anniversary: nil, continuity: "unknown",
        evidence: [], contradictions: [], inventory_complete: nil),
      threshold_facts: threshold ? [ C::ThresholdFact.new(as_of: date, basis: :silver, quotes: [ quote ], issues: []) ] : [],
      items: items, liabilities: liabilities, liability_inventory_confirmed: nil,
      history: C::History.new(start_snapshot: nil, end_snapshot: nil, confirmations: [], contradictions: [],
        coverage: C::Coverage.new(state: :incomplete, from: nil, to: date, missing_facts: [], provenance: [])),
      sync_state: C::SyncState.new(state: :ready, authorized_accounts: [], read_fingerprint: "test", coherent: true),
      warnings: [], input_revision: 0)
  end
end
