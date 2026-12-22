class SystemChargesController < ApplicationController
  before_action { @destination = Destination.from_param(params[:destination_id]) }
  before_action :set_charge, only: %i[edit update destroy]

  def create
    @charge = SystemCharge.new(charge_params(:kind).merge(destination: @destination))
    return render :edit, status: :unprocessable_content unless @charge.save

    redirect_to charges_tab, notice: "#{@charge.kind.humanize} added."
  end

  def edit; end

  def update
    return render :edit, status: :unprocessable_content unless @charge.update(charge_params)

    redirect_to charges_tab, notice: "#{@charge.kind.humanize} changed."
  end

  def destroy
    @charge.destroy!
    redirect_to charges_tab, notice: "#{@charge.kind.humanize} deleted."
  end

  private

  def charges_tab
    destination_path(@destination, tab: "charges", anchor: "details")
  end

  def set_charge
    @charge = @destination.system_charges.find(params[:id])
    return unless @charge.locked?

    redirect_to charges_tab, alert: "That amount has already started, so it can't be changed."
  end

  def charge_params(*others)
    params.require(:system_charge).permit(:amount, :starts_on, *others)
  end
end
