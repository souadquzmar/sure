require "test_helper"
require_relative "../support/zakat_test_data"

class ZakatCashSliceTest < ActionDispatch::IntegrationTest
  include ZakatTestData

  setup do
    ensure_tailwind_build
    @user = users(:empty)
    @date = Date.current - 2
    enable_zakat_preview(@user)
    @account = create_zakat_cash(@user, closing_on: @date)
    sync_zakat_account(@account)
  end

  test "renders a monetary estimate from native balances with the production policy" do
    save_zakat_period(@user, @account, @date)
    sign_in @user
    get zakat_assessment_path(date: @date)

    assert_response :success
    assert_select "dd", text: /\$5,950\.00/
    assert_select "dd", text: /\$300\.00/
    assert_equal :eligible, calculate_zakat(@user, @date).eligibility_status
    assert_includes response.headers["Cache-Control"], "no-store"
  end

  test "old facts retain their cash subtotal while awaiting policy confirmation" do
    save_zakat_period(@user, @account, @date)
    Zakat::Profile.find_by!(user: @user).date_inputs.update_all(policy_id: nil, rule_version: nil)
    sign_in @user
    get zakat_assessment_path(date: @date)

    assert_response :success
    assert_select "dd", text: /12,000/
    assert_select "dd", text: /5,950/
    assert_select "li", text: I18n.t("zakat.reasons.policy_unapproved")
    assert_no_match(/\$300\.00/, response.body)
    assert_includes response.headers["Cache-Control"], "no-store"
  end

  test "a quote-only edit of older settings does not attest to essential-needs scope" do
    save_zakat_period(@user, @account, @date)
    input = Zakat::Profile.find_by!(user: @user).date_inputs.find_by!(as_of: @date)
    input.update_columns(policy_id: nil, rule_version: nil)

    zakat_writer(@user, @date).save_date(silver_price_per_gram: "11")

    assert_nil input.reload.inventory_complete
    result = calculate_zakat(@user, @date)
    assert_equal :needs_review, result.eligibility_status
    assert_nil result.estimated_amount
  end

  test "retains decimal precision until the displayed estimate" do
    @account.entries.find_by!(name: "Retained income").update!(amount: "-0.20")
    sync_zakat_account(@account)
    save_zakat_period(@user, @account, @date)
    assert_equal BigDecimal("250.005"), calculate_zakat(@user, @date).estimated_amount
    sign_in @user

    get zakat_assessment_path(date: @date)

    assert_response :success
    assert_select "dd", text: /\$250\.01/
  end

  test "a positive native liability requires review and cannot reduce the cash subtotal" do
    debt = Account.create_and_sync({ family: @user.family, owner: @user, name: "Zakat test liability", currency: "USD",
      balance: 500, accountable: CreditCard.new }, skip_initial_sync: true, opening_balance_date: @date - 355)
    debt.entries.create!(name: "Additional card balance", date: @date, currency: "USD", amount: 100, entryable: Transaction.new)
    sync_zakat_account(debt)
    save_zakat_period(@user, @account, @date)
    zakat_writer(@user, @date).save_debt(debt.id, ownership_share: "1", remaining_attributable_principal: "300",
      eligible_principal: "300", evidence_reference: "Synthetic card statement")

    result = calculate_zakat(@user, @date)
    assert_equal :needs_review, result.eligibility_status
    assert_includes result.reason_codes, :debt_unverified
    assert_equal BigDecimal("12000"), result.supported_subtotal
    assert_nil result.eligible_deductions
    assert_nil result.estimated_amount
  end

  test "a native quote without source evidence cannot complete the assessment" do
    save_zakat_period(@user, @account, @date)
    Zakat::Profile.find_by!(user: @user).date_inputs.find_by!(as_of: @date).update_columns(silver_quote_source: " ")

    result = calculate_zakat(@user, @date)
    assert_equal :needs_review, result.eligibility_status
    assert_includes result.reason_codes, :threshold_missing
    assert_nil result.estimated_amount
  end

  test "renders the hand-computed estimate from actual native balances under a test-only pack" do
    save_zakat_period(@user, @account, @date, policy: synthetic_zakat_policy)
    sign_in @user
    get zakat_assessment_path(date: @date)

    assert_response :success
    assert_select "dd", text: /\$300\.00/
    assert_select "summary", text: /Zakat test cash/
    assert_equal BigDecimal("12000"), @account.balances.find_by!(date: @date, currency: "USD").end_cash_balance
  end
end
