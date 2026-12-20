class JobsController < ApplicationController
  FILTERS = %i[
    reference_or_cargo_or_customer_name_or_pilot_name_cont destination_eq pilot_id_eq
    promised_at_gteq promised_at_by late
  ].freeze

  def index
    @status = params[:status].presence_in(Job.statuses.keys)
    jobs = @status ? Job.where(status: @status) : Job.all
    @search = jobs.ransack(search_params)
    @search.sorts = "promised_at desc" if @search.sorts.empty?
    # The id keeps the order steady between pages when jobs tie.
    @jobs = @search.result.includes(:customer, :pilot).order(id: :desc).page(params[:page])
  end

  def show
    @job = Job.includes(:customer, :pilot, invoice: :lines).find_by!(reference: params[:id])
    @note = @job.notes.new
  end

  private

  def search_params
    params[:q].respond_to?(:permit) ? params[:q].permit(:s, *FILTERS) : {}
  end
end
