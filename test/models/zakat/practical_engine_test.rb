require_relative "../../support/zakat_unit_helper"

class Zakat::PracticalEngineTest < Minitest::Test
  include ZakatUnitData

  def test_projects_known_cash_when_hawl_history_is_incomplete
    result = Zakat::Engine.new.call(practical_input)

    assert_equal decimal(300), result.estimated_amount
    assert_equal decimal(12000), result.net_zakatable
    assert_equal :annual_projection, result.result_kind
    assert_equal :partial, result.completeness
    assert_includes result.reason_codes, :hawl_unknown
    assert_nil result.confirmed_due_amount
  end

  def test_an_unrelated_unknown_asset_does_not_suppress_known_cash
    unknown = cash(key: "jewelry").with(component_key: "asset_value", source_type: "OtherAsset",
      classification: "precious_metal", purpose: "unknown", normalized_amount: nil, source_amount: nil,
      data_state: :missing, issues: [ :missing_balance ])
    result = Zakat::Engine.new.call(practical_input(items: [ cash, unknown ]))

    assert_equal decimal(300), result.estimated_amount
    assert_equal :review, result.breakdown.last.treatment
    assert_nil result.breakdown.last.included_amount
  end

  def test_confirmed_third_party_assets_are_excluded_without_valuation_or_classification
    third_party = cash(key: "third-party").with(component_key: "asset_value", source_type: "OtherAsset",
      classification: "unknown", purpose: "unknown", ownership_state: "third_party", ownership_share: decimal(0),
      source_amount: nil, normalized_amount: nil, data_state: :missing)

    result = Zakat::Engine.new.call(practical_input(items: [ cash, third_party ]))

    assert_equal :excluded, result.breakdown.last.treatment
    assert_equal decimal(300), result.estimated_amount
  end

  def test_missing_nisab_produces_an_explicitly_conditional_projection
    result = Zakat::Engine.new.call(practical_input(threshold: false))

    assert_equal decimal(300), result.estimated_amount
    assert_nil result.nisab
    assert_includes result.reason_codes, :threshold_missing
    assert_equal :partial, result.completeness
  end

  def test_unknown_wealth_is_never_coerced_to_zero
    unknown = cash.with(normalized_amount: nil, source_amount: nil, data_state: :missing, issues: [ :missing_balance ])
    result = Zakat::Engine.new.call(practical_input(items: [ unknown ]))

    assert_nil result.estimated_amount
    assert_nil result.net_zakatable
    assert_equal :blocked, result.completeness
  end

  def test_below_nisab_projection_is_zero_without_subtracting_the_threshold
    result = Zakat::Engine.new.call(practical_input(items: [ cash(500) ]))

    assert_equal decimal(500), result.net_zakatable
    assert_equal decimal(0), result.estimated_amount
    assert_equal :below_nisab, result.eligibility_status
  end

  def test_a_changed_snapshot_cannot_display_a_projection
    input = practical_input
    result = Zakat::Engine.new.call(input.with(sync_state: input.sync_state.with(coherent: false)))

    assert_nil result.estimated_amount
    assert_includes result.reason_codes, :source_changed
  end

  def test_gold_and_silver_include_only_the_owned_eligible_resale_value
    metal = cash(3000).with(source_type: "OtherAsset", component_key: "asset_value", classification: "precious_metal",
      purpose: "personal_use", ownership_state: "joint_confirmed", ownership_share: decimal("0.5"),
      valuation: { method: "resale", metal: "gold", reference: "Jeweller scrap quote" })
    result = Zakat::Engine.new.call(practical_input(items: [ metal ]))

    assert_equal decimal(1500), result.net_zakatable
    assert_equal decimal("37.5"), result.estimated_amount
  end

  def test_investment_cash_and_trading_holdings_are_separate_components
    holdings = cash(8000).with(source_type: "Investment", component_key: "holdings", classification: "trading_share",
      purpose: "trade", valuation: { accessible: true })
    investment_cash = cash(2000).with(source_type: "Investment")
    result = Zakat::Engine.new.call(practical_input(items: [ investment_cash, holdings ]))

    assert_equal decimal(10000), result.net_zakatable
    assert_equal decimal(250), result.estimated_amount
  end

  def test_long_term_funds_require_a_justified_ratio_instead_of_a_universal_percentage
    holding = cash(20000).with(source_type: "Investment", component_key: "holdings", classification: "fund",
      purpose: "long_term_income", valuation: { accessible: true, qualifying_ratio: "0.3", ratio_source: "Dated fund composition" })
    result = Zakat::Engine.new.call(practical_input(items: [ holding ]))
    assert_equal decimal(6000), result.net_zakatable
    assert_equal decimal(150), result.estimated_amount

    unknown = holding.with(valuation: { accessible: true })
    assert_nil Zakat::Engine.new.call(practical_input(items: [ unknown ])).estimated_amount
  end

  def test_accessibility_and_crypto_verification_are_required
    crypto = cash(4000).with(source_type: "Crypto", component_key: "asset_value", classification: "crypto",
      purpose: "owned_savings", valuation: { accessible: true, common_crypto: true })
    result = Zakat::Engine.new.call(practical_input(items: [ crypto ]))
    assert_equal decimal(100), result.estimated_amount
    assert_nil Zakat::Engine.new.call(practical_input(items: [ crypto.with(valuation: { accessible: false }) ])).estimated_amount
  end

  def test_trade_goods_and_collectible_receivables_are_included_but_farm_assets_are_not
    trade = cash(2000, key: "stock").with(source_type: "OtherAsset", component_key: "asset_value",
      classification: "trade_asset", purpose: "trade")
    receivable = trade.with(source_key: "lent", classification: "receivable", valuation: { collectible: true, reference: "Collectible loan principal" })
    crop = trade.with(source_key: "crop", classification: "agriculture")
    result = Zakat::Engine.new.call(practical_input(items: [ trade, receivable, crop ]))

    assert_equal decimal(4000), result.net_zakatable
    assert_equal :review, result.breakdown.last.treatment
    assert_nil result.breakdown.last.included_amount
  end

  def test_a_dated_confirmed_principal_deduction_is_applied_once
    input = practical_input
    debt = C::Liability.new(source_key: "card", obligation_key: "card", as_of: input.assessment_date, currency: "USD",
      ownership_share: decimal(1), remaining_principal: decimal(5000), remaining_attributable_principal: decimal(4000),
      confirmed_eligible_amount: decimal(2000), normalized_eligible_amount: decimal(2000), policy_id: input.policy_id,
      rule_version: input.rule_version, payment_links: [], fx: cash.fx,
      evidence: cash.evidence, data_state: :usable, issues: [])
    result = Zakat::Engine.new.call(input.with(liabilities: [ debt ]))

    assert_equal decimal(10000), result.net_zakatable
    assert_equal decimal(250), result.estimated_amount
    duplicate = Zakat::Engine.new.call(input.with(liabilities: [ debt, debt ]))
    assert_equal decimal(12000), duplicate.net_zakatable
    assert_includes duplicate.reason_codes, :duplicate_obligation
  end

  def test_crypto_cannot_bypass_verification_by_being_relabelled_as_a_trading_share
    token = cash(4000).with(source_type: "Crypto", component_key: "asset_value", classification: "trading_share",
      purpose: "trade", valuation: { accessible: true })
    assert_nil Zakat::Engine.new.call(practical_input(items: [ token ])).estimated_amount
  end

  def test_complete_hawl_uses_each_endpoint_and_the_whole_net_base
    input = practical_input
    start_date = input.assessment_date - 354
    start_item = cash(595, date: start_date)
    endpoint = C::Endpoint.new(date: start_date, items: [ start_item ], liabilities: [], liability_inventory_confirmed: true,
      threshold_as_of: start_date, capacity: "confirmed_eligible", evidence: start_item.evidence, inventory_complete: true)
    start_quote = input.threshold_facts.first.quotes.first.with(quoted_on: start_date, fx: start_item.fx, evidence: start_item.evidence)
    complete = input.with(eligibility: input.eligibility.with(capacity: "confirmed_eligible", hawl_start: start_date,
      lunar_anniversary: input.assessment_date, continuity: "confirmed_no_depletion", inventory_complete: true),
      liability_inventory_confirmed: true,
      threshold_facts: input.threshold_facts + [ C::ThresholdFact.new(as_of: start_date, basis: :silver, quotes: [ start_quote ], issues: []) ],
      history: input.history.with(start_snapshot: endpoint, coverage: input.history.coverage.with(state: :user_confirmed)))
    result = Zakat::Engine.new.call(complete)

    assert_equal :complete, result.completeness
    assert_equal :eligible, result.eligibility_status
    assert_equal BigDecimal("300"), result.estimated_amount
    assert_equal BigDecimal("12000"), result.net_zakatable
    assert_equal :completed_hawl, result.result_kind
  end

  def test_an_unrelated_sync_does_not_block_a_known_component_but_a_syncing_component_stays_unknown
    input = practical_input
    result = Zakat::Engine.new.call(input.with(sync_state: input.sync_state.with(state: :updating)))
    assert_equal decimal(300), result.estimated_amount
    busy = cash(key: "busy").with(data_state: :stale, issues: [ :sync_pending ])
    mixed = Zakat::Engine.new.call(input.with(items: [ cash, busy ]))
    assert_equal decimal(300), mixed.estimated_amount
    assert_equal :partial, mixed.completeness
    assert_nil mixed.breakdown.last.included_amount
  end
end
