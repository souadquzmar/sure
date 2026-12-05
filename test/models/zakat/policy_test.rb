require "test_helper"
require_relative "../../support/zakat_test_data"

class Zakat::PolicyTest < ActiveSupport::TestCase
  include ZakatTestData

  test "registers the team-selected policy and keeps synthetic IDs out of production" do
    policy = Zakat::Policy.resolve("hanafi-monetary-v1", "1")
    assert_equal policy, Zakat::Policy.current
    assert_predicate policy, :supported?
    assert_equal({ silver: BigDecimal("595") }, policy.weights)
    assert_equal :no_debts, policy.debt_treatment
    assert_nil Zakat::Policy.resolve("hanafi-monetary-v1", "2")
    assert_nil Zakat::Policy.resolve("synthetic-cash-v1", "1")
  end

  test "rejects a policy with an unknown calendar or absent approval reference" do
    policy = synthetic_zakat_policy
    assert_predicate policy, :supported?
    assert_not policy.with(calendar: :solar_year).supported?
    assert_not policy.with(approval_reference: nil).supported?
  end
end
