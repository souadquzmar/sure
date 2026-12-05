class Zakat::AssessmentsController < Zakat::BaseController
  def show
    @date = assessment_date(params[:date])
    input = Zakat::PracticalReader.new(user: Current.user, requested_date: @date).call
    @assessment = Zakat::Presenter.new(user: Current.user, input: input, result: Zakat::Engine.new.call(input))
    @monthly = Zakat::MonthlySeries.new(user: Current.user, on: @date, reporting_currency: input.currency).call if params[:monthly] == "1"
  end

  def refresh_prices
    @date = assessment_date(params[:date])
    profile = Zakat::Profile.find_by(user: Current.user)
    currency = profile&.date_inputs&.find_by(as_of: @date)&.currency || profile&.reporting_currency || Current.family.currency
    Zakat::MetalPrices.new.fetch(on: @date, currency:, refresh: true)
    redirect_to zakat_assessment_path(date: @date), status: :see_other
  end
end
