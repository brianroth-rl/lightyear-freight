class PilotsController < ApplicationController
  include TableSearch

  FILTERS = %i[name_or_ship_name_cont status_eq flying].freeze

  def index
    @search = table_search(Pilot.all, filters: FILTERS, sort: "name asc")
    @pilots = table_page(@search.result)
    @job_counts = Job.group(:pilot_id).count
    @flying_counts = Job.in_transit.group(:pilot_id).count
    # Keep this in step with Job#late? and the on_time sort in Pilot.
    @on_time = Job.delivered.group(:pilot_id).average(Arel.sql("jobs.delivered_at <= jobs.promised_at"))
  end
end
