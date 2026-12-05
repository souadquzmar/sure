class Zakat::MonthlySeries
  Point = Data.define(:date, :result)

  def initialize(user:, on:, reporting_currency: nil, reader: ->(**attributes) { Zakat::PracticalReader.new(**attributes).call })
    @user, @on = user, on
    @reporting_currency = reporting_currency
    @reader = reader
  end

  def call
    currency = @reporting_currency || (@user && (Zakat::Profile.find_by(user: @user)&.reporting_currency || @user.family.currency))
    (1..12).to_a.reverse.map do |offset|
      date = (@on.beginning_of_month - offset.months).end_of_month
      input = @reader.call(user: @user, requested_date: date, cached_prices_only: true, reporting_currency: currency)
      Point.new(date:, result: Zakat::Engine.new.call(input))
    end
  end
end
