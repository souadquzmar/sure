class Zakat::BalanceObservation
  Observation = Data.define(:id, :date, :currency, :end_balance, :end_cash_balance, :end_non_cash_balance, :updated_at, :source)

  def call(account:, on:, balances:)
    preceding = balances.select { |row| row.currency == account.currency && row.date.between?(on - 31, on) }.max_by(&:date)
    return preceding if preceding
    return unless on == Date.current && account.accountable_type != "Investment"
    return unless account.updated_at.to_date.between?(on - 7, on)

    amount = Zakat::Contract.decimal(account.balance)
    return unless amount && amount >= 0

    cash = account.accountable_type == "Depository" ? amount : Zakat::Contract::ZERO
    Observation.new(id: account.id, date: account.updated_at.to_date, currency: account.currency, end_balance: amount,
      end_cash_balance: cash, end_non_cash_balance: amount - cash, updated_at: account.updated_at, source: :current_account)
  end
end
