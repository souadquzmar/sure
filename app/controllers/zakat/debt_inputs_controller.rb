class Zakat::DebtInputsController < Zakat::BaseController
  before_action :require_non_guest!

  def update
    write_input(Zakat::InputWriter::DEBT_FIELDS) { |writer, attributes| writer.save_debt(params[:account_id], attributes) }
  end

  private
    def input_policy
      Zakat::Policy.practical
    end

    def input_destination
      zakat_setup_path(date: @date, step: "debts")
    end
end
