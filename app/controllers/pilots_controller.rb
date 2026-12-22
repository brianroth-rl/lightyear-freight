class PilotsController < ApplicationController
  include TableSearch

  FILTERS = %i[name_or_ship_name_cont status_eq flying].freeze
  JOB_FILTERS = %i[
    reference_or_cargo_or_customer_name_cont status_eq destination_eq promised_at_gteq promised_at_by late seller_id_eq
  ].freeze
  TABS = %w[plan jobs].freeze

  def index
    @search = table_search(Pilot.all, filters: FILTERS, sort: "name asc")
    @pilots = table_page(@search.result)
    @job_counts = Job.group(:pilot_id).count
    @flying_counts = Job.in_transit.group(:pilot_id).count
    # Keep this in step with Job#late? and the on_time sort in Pilot.
    @on_time = Job.delivered.group(:pilot_id).average(Arel.sql("jobs.delivered_at <= jobs.promised_at"))
  end

  def show
    @pilot = Pilot.find(params[:id])
    @plan = PilotPlan.new(@pilot)
    # Links to filtered jobs don't have to name the tab.
    @tab = params[:tab].presence_in(TABS) || (params[:q].present? ? "jobs" : "plan")
    load_jobs if @tab == "jobs"
  end

  private

  def load_jobs
    @search = table_search(@pilot.jobs, filters: JOB_FILTERS, sort: "promised_at desc")
    @jobs = table_page(@search.result.includes(:customer, :seller, :pilot))
  end
end
