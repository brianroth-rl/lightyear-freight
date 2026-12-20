class TariffsController < ApplicationController
  before_action { @destination = Destination.from_param(params[:destination_id]) }
  before_action :set_tariff, only: %i[edit update destroy]

  def create
    @tariff = Tariff.new(tariff_params.merge(destination: @destination))
    return render :edit, status: :unprocessable_entity unless @tariff.save

    redirect_to destination_path(@destination, anchor: "tariffs"), notice: "Tariff rate added."
  end

  def edit; end

  def update
    return render :edit, status: :unprocessable_entity unless @tariff.update(tariff_params)

    redirect_to destination_path(@destination, anchor: "tariffs"), notice: "Tariff rate changed."
  end

  def destroy
    @tariff.destroy!
    redirect_to destination_path(@destination, anchor: "tariffs"), notice: "Tariff rate deleted."
  end

  private

  def set_tariff
    @tariff = @destination.tariffs.find(params[:id])
    return unless @tariff.locked?

    redirect_to destination_path(@destination, anchor: "tariffs"), alert: "That rate has already started, so it can't be changed."
  end

  def tariff_params
    params.require(:tariff).permit(:rate, :starts_on)
  end
end
