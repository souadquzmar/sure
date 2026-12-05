require_relative "../../support/zakat_unit_helper"

class Zakat::MetalValuationTest < Minitest::Test
  def test_values_standard_jewelry_at_pure_content_scrap_estimate
    result = Zakat::MetalValuation.new.call(metal: "gold", grams: "100", purity: "0.75", price_per_gram: "60")
    assert_equal BigDecimal("4500"), result.amount
    assert_equal :estimated, result.state
  end

  def test_uses_dated_independent_eligible_resale_value_without_requiring_weight
    result = Zakat::MetalValuation.new.call(metal: "silver", resale_value: "1250", reference: "Dated jeweller quote")
    assert_equal BigDecimal("1250"), result.amount
    assert_equal :verified, result.state
  end

  def test_unusual_alloys_and_missing_weights_require_review
    low = Zakat::MetalValuation.new.call(metal: "gold", grams: "100", purity: "0.375", price_per_gram: "60")
    assert_nil low.amount
    assert_equal :alloy_review, low.state
    assert_nil Zakat::MetalValuation.new.call(metal: "gold", purity: "0.75", price_per_gram: "60").amount
  end
end
