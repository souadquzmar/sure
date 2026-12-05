require_relative "../../support/zakat_unit_helper"
require "ostruct"

class Zakat::BalanceObservationTest < Minitest::Test
  def setup
    @account = OpenStruct.new(id: "cash", currency: "USD", accountable_type: "Depository", balance: BigDecimal("12000"), updated_at: Time.current)
  end

  def test_current_cached_balance_can_be_used_with_its_actual_observation_date
    observation = Zakat::BalanceObservation.new.call(account: @account, on: Date.current, balances: [])
    assert observation
    assert_equal BigDecimal("12000"), observation.end_cash_balance
    assert_equal @account.updated_at.to_date, observation.date
  end

  def test_a_current_balance_is_never_used_for_a_historical_date
    assert_nil Zakat::BalanceObservation.new.call(account: @account, on: Date.current - 30, balances: [])
  end

  def test_preceding_snapshots_are_selected_without_future_observations
    before = OpenStruct.new(currency: "USD", date: Date.current - 3)
    after = OpenStruct.new(currency: "USD", date: Date.current + 1)
    assert_equal before, Zakat::BalanceObservation.new.call(account: @account, on: Date.current - 2, balances: [ after, before ])
  end
end
