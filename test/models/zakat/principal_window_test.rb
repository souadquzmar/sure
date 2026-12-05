require_relative "../../support/zakat_unit_helper"
require "ostruct"

class Zakat::PrincipalWindowTest < Minitest::Test
  def payment(date, principal)
    OpenStruct.new(date:, principal: OpenStruct.new(amount: BigDecimal(principal.to_s)), interest: OpenStruct.new(amount: 100))
  end

  def test_only_unpaid_principal_within_one_lunar_year_is_deducted
    date = Date.new(2025, 3, 1)
    payments = [ payment(date - 1, 800), payment(date, 100), payment(date + 30, 200), payment(date + 354, 300), payment(date + 355, 900) ]
    assert_equal BigDecimal("600"), Zakat::PrincipalWindow.new.call(payments:, on: date, outstanding: BigDecimal("10000"))
  end

  def test_deduction_is_capped_at_the_actual_outstanding_principal
    date = Date.new(2025, 3, 1)
    assert_equal BigDecimal("100"), Zakat::PrincipalWindow.new.call(payments: [ payment(date + 30, 200) ], on: date, outstanding: BigDecimal("100"))
  end

  def test_unknown_and_invalid_principal_are_not_treated_as_zero
    date = Date.new(2025, 3, 1)
    assert_nil Zakat::PrincipalWindow.new.call(payments: [], on: date, outstanding: nil)
    assert_nil Zakat::PrincipalWindow.new.call(payments: [ payment(date + 30, -10) ], on: date, outstanding: BigDecimal("100"))
  end

  def test_a_matured_schedule_does_not_prove_an_outstanding_debt_has_zero_due_principal
    date = Date.new(2025, 3, 1)
    assert_nil Zakat::PrincipalWindow.new.call(payments: [ payment(date - 1, 200) ], on: date, outstanding: BigDecimal("100"))
  end
end
