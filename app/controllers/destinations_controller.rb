# The pages call these star systems. A destination is where a job is going.
class DestinationsController < ApplicationController
  include TableSearch

  FILTERS = %i[name_or_known_for_cont region_eq in_progress with_charges].freeze
  JOB_FILTERS = %i[
    reference_or_cargo_or_customer_name_or_pilot_name_cont status_eq pilot_id_eq promised_at_gteq promised_at_by late seller_id_eq
  ].freeze
  # The tab in the address => its name on the page.
  TABS = { "jobs" => "Jobs", "nearest" => "Nearby systems", "charges" => "System charges" }.freeze

  def index
    @search = table_search(Destination.all, filters: FILTERS, sort: "name asc")
    @destinations = table_page(@search.result.includes(:system_charges))
    @job_counts = Job.group(:destination).count
    @in_progress_counts = Job.in_progress.group(:destination).count
    @tons_delivered = Job.delivered.group(:destination).sum(:mass_tonnes)
    # Keep this in step with Job#late? and the on_time sort in Destination.
    @on_time = Job.delivered.group(:destination).average(Arel.sql("jobs.delivered_at <= jobs.promised_at"))
  end

  def show
    @destination = Destination.from_param(params[:id])
    @tab = params[:tab].presence_in(TABS.keys) || "jobs"
    load_jobs if @tab == "jobs"
  end

  private

  def load_jobs
    @search = table_search(@destination.jobs, filters: JOB_FILTERS, sort: "promised_at desc")
    @jobs = table_page(@search.result.includes(:customer, :seller, :pilot))
  end
end
