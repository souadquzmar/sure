require "application_system_test_case"
require_relative "../support/zakat_test_data"

class ZakatAssessmentTest < ApplicationSystemTestCase
  include ZakatTestData

  setup do
    @user = users(:empty)
    @date = Date.current - 2
    enable_zakat_preview(@user)
    @account = create_zakat_cash(@user, closing_on: @date)
    sync_zakat_account(@account)
  end

  test "opens Zakat settings and saves a private quote for the selected date" do
    sign_in @user
    assert_link "Zakat", href: zakat_assessment_path
    visit zakat_assessment_path(date: @date)
    click_link "Assessment settings"

    quote_source = "Synthetic system test quote"
    fill_in "Price per gram", with: "10"
    fill_in "Quote currency code", with: "USD"
    fill_in "Quote date", with: @date
    assert_field "Quote date", with: @date.iso8601
    fill_in "Quote source", with: quote_source
    click_button "Save dated confirmation"

    assert_current_path zakat_assessment_path(date: @date)
    assert_text "Dated confirmation saved."
    assert_text "Valuation date #{I18n.l(@date, format: :long)}"
    quote = Zakat::Profile.find_by!(user: @user).date_inputs.find_by!(as_of: @date)
    assert_equal [ @date, "USD", BigDecimal("10"), quote_source ],
      [ quote.silver_quote_on, quote.silver_quote_currency, quote.silver_price_per_gram, quote.silver_quote_source ]
    assert_equal [ "hanafi-monetary-v1", "1" ], [ quote.policy_id, quote.rule_version ]
    assert_no_text quote_source
    assert_selector :xpath, "//dt[.='Assessment-date threshold']/following-sibling::dd", text: "$5,950.00", exact_text: true
    assert_no_selector :xpath, "//dt[.='Start-date threshold']/following-sibling::dd"
    assert_selector "[data-testid='zakat-expected']", text: "$300.00", exact_text: true
    assert_text :visible, /conditional projection/i
    assert_text :visible, /ownership/i
    assert_no_text "Unavailable"

    visit zakat_assessment_path(date: @date - 1)
    assert_no_selector :xpath, "//dt[.='Assessment-date threshold']/following-sibling::dd"
    assert_no_text "$5,950.00"
  end

  test "the native sync toast refreshes the selected historical assessment" do
    save_zakat_period(@user, @account, @date)
    sign_in @user
    visit zakat_assessment_path(date: @date)
    assert_text "12,000.00"

    entry = @account.entries.create!(name: "Backdated spending", date: @date - 1, currency: "USD", amount: 2_000, entryable: Transaction.new)
    entry.sync_account_later
    @account.syncs.pending.ordered.first!.perform
    stream = Turbo::StreamsChannel.send(:stream_name_from, [ @user.family ])
    broadcast = ActionCable.server.pubsub.broadcasts(stream).map { |payload| JSON.parse(payload) }
      .reverse.find { |message| message.include?('target="sync-toast"') }
    assert broadcast, "expected a native family sync completion broadcast"

    # The test Cable adapter records the stream. Deliver its real message to Turbo.
    page.execute_script("Turbo.renderStreamMessage(arguments[0])", broadcast)
    assert_text "10,000.00"
    assert_current_path zakat_assessment_path(date: @date)
  end

  test "guided setup confirms detected accounts together and the estimate fits a narrow viewport" do
    sign_in @user
    visit zakat_setup_path(date: @date, step: "assets")
    select "Cash and savings", from: "Zakat treatment"
    select "Entirely mine", from: "Beneficial ownership"
    click_button "Save and continue"

    assert_current_path zakat_setup_path(date: @date, step: "metals")
    input = Zakat::Profile.find_by!(user: @user).asset_inputs.sole
    assert_equal [ @account.id, "monetary_cash", BigDecimal("1"), true ],
      [ input.account_id, input.classification, input.ownership_share, input.applies_forward ]
    page.current_window.resize_to(390, 844)
    visit zakat_assessment_path(date: @date)
    assert_selector "[data-testid='zakat-expected']", text: "$300.00"
    assert page.evaluate_script("(() => { const el = document.querySelector('[data-testid=zakat-dashboard]'); return el.scrollWidth <= el.clientWidth; })()")
    assert_no_selector "[data-testid='zakat-dashboard'] table"
    assert_no_text "Unavailable"
  end
end
