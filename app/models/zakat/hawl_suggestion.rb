class Zakat::HawlSuggestion
  Suggestion = Data.define(:first_record_on, :start_on, :anniversary_on)

  def initialize(user:, on:, currency:)
    @user, @on, @currency = user, on, currency
  end

  def call
    accounts = @user.accessible_accounts.historical.where(owner: @user, accountable_type: "Depository", currency: @currency)
    balances = Balance.where(account: accounts, currency: @currency, date: ..@on)
    first_record = balances.minimum(:date)
    # A record's existence alone cannot establish first attainment of Nisab.
    dates = balances.distinct.order(:date).limit(24).pluck(:date)
    start = dates.find do |date|
      quote = Zakat::MetalPrices.new.fetch(on: date, currency: @currency, cached_only: true)[:silver]
      quote && balances.where(date:).sum(:end_cash_balance) >= quote.price_per_gram * Zakat::Policy::SILVER_NISAB_GRAMS
    end
    Suggestion.new(first_record_on: first_record, start_on: start,
      anniversary_on: (Zakat::LunarCalendar.anniversary(start) if start))
  end
end
