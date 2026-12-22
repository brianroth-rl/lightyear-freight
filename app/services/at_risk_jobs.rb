# Finds jobs that aren't late yet but probably will be, while there is still time to do something.
#
# A job needs the travel time that was fixed when it was booked. Jobs booked before we kept that need 3 days.
#
# The 3 days and the 12 hours come from replaying 1,157 past deliveries in December 2026. All 21 jobs picked up with
# less than 3 days to go were late, and so were all 36 that hadn't arrived with 12 hours to go. Jobs that were merely
# taking longer than usual weren't late, so that isn't used.
class AtRiskJobs
  OLDER_TRIPS_NEED = 72
  TRIP = "INTERVAL COALESCE(jobs.travel_hours, #{OLDER_TRIPS_NEED}) HOUR".freeze
  ARRIVE_BEFORE = 12.hours

  # Returns each job with the reason it is at risk.
  def call
    not_picked_up.index_with { |job| not_picked_up_reason(job) }.merge(not_arrived.index_with { |job| not_arrived_reason(job) })
  end

  private

  def not_picked_up
    Job.scheduled.where(promised_at: Time.current..).where("jobs.promised_at < ? + #{TRIP}", Time.current).includes(:pilot)
  end

  def not_arrived
    due = Job.in_transit.where(promised_at: Time.current..).where.not(id: JobEvent.arrived.select(:job_id))
    due.where(promised_at: ...ARRIVE_BEFORE.from_now).or(due.where("jobs.promised_at < jobs.picked_up_at + #{TRIP}"))
  end

  def not_picked_up_reason(job)
    carrying = job.pilot_carrying.map(&:reference)
    busy = " #{job.pilot.name} is still flying #{carrying.to_sentence}." if carrying.any?
    return "#{promised(job)}, less than 3 days away, and not picked up yet.#{busy}" if job.travel_hours.nil?

    "#{promised(job)}, but the trip takes about #{StarMap.days(job.travel_hours)}, and it hasn't been picked up yet.#{busy}"
  end

  def not_arrived_reason(job)
    return "#{promised(job)}, less than 12 hours away, and hasn't arrived." if job.promised_at < ARRIVE_BEFORE.from_now

    return "#{promised(job)}, but picked up less than 3 days before that, and hasn't arrived." if job.travel_hours.nil?

    "#{promised(job)}, but picked up too late for a trip of about #{StarMap.days(job.travel_hours)}, and hasn't arrived."
  end

  def promised(job)
    "Promised for #{job.promised_at.strftime('%-d %b %Y, %H:%M')}"
  end
end
