class Zakat::MetalInputsController < Zakat::BaseController
  before_action :require_non_guest!

  def create
    save_metal(nil)
  end

  def update
    save_metal(params[:id])
  end

  def destroy
    write_input([]) { |writer, _| writer.delete_metal(params[:id]) }
  end

  private
    def save_metal(id)
      write_input(%i[name metal grams purity ownership_share currency resale_value reference account_id disposed_on]) do |writer, attributes|
        writer.save_metal(id, attributes)
      end
    end

    def input_destination
      zakat_setup_path(date: @date, step: "metals")
    end
end
