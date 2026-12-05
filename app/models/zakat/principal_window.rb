class Zakat::PrincipalWindow
  def call(payments:, on:, outstanding:)
    principal = Zakat::Contract.decimal(outstanding)
    return unless principal && principal >= 0

    anniversary = Zakat::LunarCalendar.anniversary(on)
    upcoming = payments.select { |payment| payment.date.between?(on, anniversary) }
    return if upcoming.empty? && principal.positive?
    amounts = upcoming.map { |payment| Zakat::Contract.decimal(payment.principal&.amount) }
    return if amounts.any? { |amount| amount.nil? || amount.negative? }

    [ amounts.sum(Zakat::Contract::ZERO), principal ].min
  end
end
