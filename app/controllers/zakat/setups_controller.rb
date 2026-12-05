class Zakat::SetupsController < Zakat::BaseController
  STEPS = %w[preferences assets metals debts hawl review].freeze
  before_action :require_non_guest!
  before_action :load_step

  def show
    input = Zakat::PracticalReader.new(user: Current.user, requested_date: @date).call
    @assessment = Zakat::Presenter.new(user: Current.user, input:, result: Zakat::Engine.new.call(input))
    @profile = Zakat::Profile.find_by(user: Current.user)
    @revision = @profile&.input_revision || 0
    @settings = @profile&.date_inputs&.find_by(as_of: @date) || Zakat::DateInput.new(as_of: @date, currency: Current.family.currency)
    @suggestion = Zakat::HawlSuggestion.new(user: Current.user, on: @date, currency: @assessment.result.currency).call
    @metal = Zakat::MetalInput.new(as_of: @date, currency: @assessment.result.currency, ownership_share: 1)
  end

  def update
    @date = assessment_date(params[:date])
    submitted = params.require(:zakat)
    raise ActionController::BadRequest unless submitted.is_a?(ActionController::Parameters) && submitted[:revision].is_a?(String)
    writer = Zakat::InputWriter.new(user: Current.user, as_of: @date, revision: submitted.fetch(:revision), policy: Zakat::Policy.practical)
    case @step
    when "preferences"
      writer.save_date(submitted.permit(*Zakat::InputWriter::DATE_FIELDS).to_h)
    when "hawl"
      writer.save_hawl(submitted.permit(*Zakat::InputWriter::DATE_FIELDS).to_h,
        confirm_start: submitted[:confirm_start] == "1")
    when "assets"
      rows = submitted.fetch(:accounts, ActionController::Parameters.new)
      raise ActionController::BadRequest unless rows.is_a?(ActionController::Parameters)

      attributes = {}
      rows.each do |key, values|
        raise ActionController::BadRequest unless values.is_a?(ActionController::Parameters)

        id, component = key.split(":", 2)
        permitted = values.permit(*Zakat::InputWriter::ASSET_FIELDS.excluding(:valuation), valuation: %i[metal grams purity method reference qualifying_ratio ratio_source ratio_estimated accessible collectible retirement common_crypto use_account_value])
        attributes[id] ||= []
        attributes[id] << permitted.to_h.merge(component ? { "component_key" => component } : {})
      end
      if submitted[:facts_from].present?
        from = assessment_date(submitted[:facts_from])
        raise ActionController::BadRequest if from > @date

        writer = Zakat::InputWriter.new(user: Current.user, as_of: from, revision: submitted.fetch(:revision), policy: Zakat::Policy.practical)
      end
      writer.save_assets(attributes)
    when "review"
      writer.save_progress(6)
    else
      writer.save_progress(STEPS.index(@step) + 1)
    end
    next_step = STEPS[STEPS.index(@step) + 1]
    redirect_to(next_step ? zakat_setup_path(date: @date, step: next_step) : zakat_assessment_path(date: @date), status: :see_other)
  end

  private
    def load_step
      @date = assessment_date(params[:date])
      @step = params[:step].presence || "preferences"
      raise ActionController::BadRequest unless STEPS.include?(@step)
    end
end
