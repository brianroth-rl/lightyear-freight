class JobsController < ApplicationController
  include TableSearch

  FILTERS = %i[
    reference_or_cargo_or_customer_name_or_pilot_name_cont destination_eq pilot_id_eq seller_id_eq
    promised_at_gteq promised_at_by late
  ].freeze
  # Current jobs are the ones scheduled or in transit.
  LISTS = ["current", "all", *Job.statuses.keys].freeze
  TABS = %w[activity invoice reviews].freeze

  def index
    @list = params[:status].presence_in(LISTS) || "current"
    @search = table_search(listed_jobs, filters: FILTERS, sort: @list == "current" ? "promised_at asc" : "promised_at desc")
    @jobs = table_page(@search.result.includes(:customer, :seller, :pilot))
    @unfinished = Booking.open.started.includes(:customer, :seller).order(updated_at: :desc)
  end

  def show
    @job = Job.includes(:customer, :seller, :pilot, invoice: :lines).find_by!(reference: params[:id])
    @note = @job.notes.new
    @tab = params[:tab].presence_in(TABS)
  end

  private

  def listed_jobs
    case @list
    when "current" then Job.in_progress
    when "all" then Job.all
    else Job.where(status: @list)
    end
  end
end
