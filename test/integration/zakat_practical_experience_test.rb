require "test_helper"
require_relative "../support/zakat_test_data"

class ZakatPracticalExperienceTest < ActionDispatch::IntegrationTest
  include ZakatTestData

  setup do
    @user = users(:empty)
    @date = Date.current - 2
    enable_zakat_preview(@user)
    @account = create_zakat_cash(@user, closing_on: @date)
    sync_zakat_account(@account)
    sign_in @user
  end

  test "first visit projects detected cash with explicit ownership and Hawl assumptions" do
    get zakat_assessment_path(date: @date)

    assert_response :success
    assert_select "[data-testid='zakat-expected']", text: /300\.00/
    assert_select "a", text: /Get started/
    assert_no_match(/Unavailable/, response.body)
    assert_match(/ownership/i, response.body)
    assert_match(/projection/i, response.body)
  end

  test "Arabic assessments render their own localized reading direction in the Sure layout" do
    get zakat_assessment_path(date: @date, locale: :ar)

    assert_response :success
    assert_select "[data-testid='zakat-dashboard'][lang='ar'][dir='rtl'] h1", text: "الزكاة"
    assert_select "[data-testid='zakat-expected']", text: /300\.00/
  end

  test "the dashboard shows included amounts and a direct task for unresolved debt" do
    debt = Account.create_and_sync({ family: @user.family, owner: @user, name: "Credit card to review", currency: "USD",
      balance: 500, accountable: CreditCard.new }, skip_initial_sync: true, opening_balance_date: @date)
    sync_zakat_account(debt)

    get zakat_assessment_path(date: @date)

    assert_response :success
    assert_select "summary", text: /Zakat test cash.*\$12,000\.00/m
    assert_select "dt", text: "Applied Zakat rate"
    assert_select "dd", text: "2.5%"
    assert_select "dt", text: "Included eligible deductions"
    assert_select "dd", text: "$0.00"
    assert_select "p", text: /total reflects the deductions included so far/i
    assert_select "a[href=?]", zakat_setup_path(date: @date, step: "debts"), text: "Review eligible debts"
    assert_select "section[aria-labelledby='zakat-breakdown']", text: /Credit card to review/
    assert_no_match(/METALPRICE_API_KEY/, response.body)
  end

  test "one revision confirms multiple classifications and continuing ownership atomically" do
    other = create_zakat_cash(@user, closing_on: @date)
    sync_zakat_account(other)
    patch zakat_setup_path, params: { date: @date, step: "assets", zakat: { revision: "0", accounts: {
      @account.id => { classification: "monetary_cash", purpose: "owned_savings", ownership_status: "confirmed", applies_forward: "1" },
      other.id => { classification: "monetary_cash", purpose: "owned_savings", ownership_status: "confirmed", applies_forward: "1" }
    } } }

    assert_response :redirect
    profile = Zakat::Profile.find_by!(user: @user)
    assert_equal 1, profile.input_revision
    assert_equal 2, profile.asset_inputs.count
    assert profile.asset_inputs.all?(&:applies_forward?)
    assert_equal BigDecimal("600"), Zakat::Engine.new.call(Zakat::PracticalReader.new(user: @user,
      requested_date: @date).call).estimated_amount
  end

  test "bulk confirmation cannot annotate another family's accounts or partially save a batch" do
    forbidden = accounts(:depository)
    assert_no_difference "Zakat::AssetInput.count" do
      patch zakat_setup_path, params: { date: @date, step: "assets", zakat: { revision: "0", accounts: {
        @account.id => { classification: "monetary_cash", purpose: "owned_savings", ownership_status: "confirmed" },
        forbidden.id => { classification: "monetary_cash", purpose: "owned_savings", ownership_status: "confirmed" }
      } } }
    end
    assert_response :not_found
  end

  test "backdated changes refresh practical monthly snapshots after native materialization" do
    input = Zakat::PracticalReader.new(user: @user, requested_date: @date).call
    assert_equal BigDecimal("300"), Zakat::Engine.new.call(input).estimated_amount
    monthly = Zakat::MonthlySeries.new(user: @user, on: @date)
    month_end = @date.beginning_of_month - 1
    assert_equal BigDecimal("250"), monthly.call.find { |point| point.date == month_end }.result.estimated_amount
    @account.entries.create!(name: "Earlier spending", date: month_end, amount: 2000, currency: "USD", entryable: Transaction.new)
    sync_zakat_account(@account)
    refreshed = Zakat::PracticalReader.new(user: @user, requested_date: @date).call

    assert_equal BigDecimal("250"), Zakat::Engine.new.call(refreshed).estimated_amount
    assert_not_equal input.sync_state.read_fingerprint, refreshed.sync_state.read_fingerprint
    assert_equal BigDecimal("200"), monthly.call.find { |point| point.date == month_end }.result.estimated_amount
  end

  test "linked metal valuations replace the native asset once and preserve financial source rows" do
    account = Account.create_and_sync({ family: @user.family, owner: @user, name: "Gold jewelry", currency: "USD",
      balance: 3000, accountable: OtherAsset.new }, skip_initial_sync: true, opening_balance_date: @date - 355)
    sync_zakat_account(account)
    before = [ account.reload.balance, account.entries.count, account.balances.count ]
    post zakat_metal_inputs_path, params: { zakat: { as_of: @date.iso8601, revision: "0", name: "Gold jewelry",
      metal: "gold", ownership_share: "1", currency: "USD", resale_value: "3000", reference: "Eligible dated jeweller valuation", account_id: account.id } }

    assert_response :see_other
    input = Zakat::PracticalReader.new(user: @user, requested_date: @date).call
    result = Zakat::Engine.new.call(input)
    assert_equal BigDecimal("15000"), result.net_zakatable
    assert_equal BigDecimal("375"), result.estimated_amount
    assert_not_includes result.breakdown.map(&:source_key), account.id
    assert_equal 1, result.breakdown.count { |row| row.classification == "precious_metal" }
    assert_equal before, [ account.reload.balance, account.entries.count, account.balances.count ]
  end

  test "malformed bulk payloads return a bad request rather than writing confirmations" do
    patch zakat_setup_path(date: @date, step: "assets"), params: { zakat: "invalid" }
    assert_response :bad_request
    assert_not Zakat::Profile.exists?(user: @user)
  end

  test "setup continues through account review when there are no assets" do
    user = users(:empty)
    @account.destroy!

    patch zakat_setup_path(date: @date, step: "assets"), params: { zakat: { revision: "0" } }

    assert_redirected_to zakat_setup_path(date: @date, step: "metals")
    assert_equal 2, Zakat::Profile.find_by!(user:).setup_step
  end

  test "a saved fallback metal quote values jewelry by weight on the assessment date" do
    writer = Zakat::InputWriter.new(user: @user, as_of: @date, revision: 0, policy: Zakat::Policy.practical)
    writer.save_date(currency: "USD", gold_price_per_gram: "50", gold_quote_on: @date,
      gold_quote_currency: "USD", gold_quote_source: "Dated independent quote")
    post zakat_metal_inputs_path, params: { zakat: { as_of: @date.iso8601, revision: "1", name: "Gold jewelry",
      metal: "gold", grams: "20", purity: "0.75", ownership_share: "1", currency: "USD" } }

    assert_response :see_other
    input = Zakat::PracticalReader.new(user: @user, requested_date: @date, cached_prices_only: true).call
    result = Zakat::Engine.new.call(input)
    assert_equal BigDecimal("318.75"), result.estimated_amount
    assert_equal BigDecimal("750"), result.breakdown.find { |row| row.classification == "precious_metal" }.included_amount
  end

  test "an exact native jewelry value can be confirmed as eligible resale value" do
    account = Account.create_and_sync({ family: @user.family, owner: @user, name: "Gold jewelry", currency: "USD",
      balance: 3000, accountable: OtherAsset.new }, skip_initial_sync: true, opening_balance_date: @date)
    sync_zakat_account(account)
    assert_equal BigDecimal("3000"), account.balances.find_by!(date: @date, currency: "USD").end_balance
    Zakat::InputWriter.new(user: @user, as_of: @date, revision: 0, policy: Zakat::Policy.practical)
      .save_assets(account.id => { classification: "precious_metal", ownership_status: "confirmed",
        valuation: { metal: "gold", use_account_value: "true", reference: "Dated scrap valuation" } })

    input = Zakat::PracticalReader.new(user: @user, requested_date: @date).call
    result = Zakat::Engine.new.call(input)

    row = result.breakdown.find { |entry| entry.source_key == account.id }
    assert_equal BigDecimal("3000"), row.included_amount, row.reason_codes.inspect
    assert_equal BigDecimal("375"), result.estimated_amount
  end

  test "manual quote fallback preserves an existing practical policy and inventory confirmation" do
    Zakat::InputWriter.new(user: @user, as_of: @date, revision: 0, policy: Zakat::Policy.practical)
      .save_date(currency: "USD", inventory_complete: true)
    patch zakat_profile_path, params: { zakat: { as_of: @date.iso8601, revision: "1", silver_price_per_gram: "1",
      silver_quote_on: @date.iso8601, silver_quote_currency: "USD", silver_quote_source: "Independent quote" } }

    assert_response :see_other
    input = Zakat::Profile.find_by!(user: @user).date_inputs.sole
    assert_equal "hanafi-practical-v2", input.policy_id
    assert_equal true, input.inventory_complete
  end
end
