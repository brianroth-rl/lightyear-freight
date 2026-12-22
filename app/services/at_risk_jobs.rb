# Finds jobs that aren't late yet but probably will be, while there is still time to do something.
#
# The cutoffs come from replaying 1,157 past deliveries in December 2026. All 21 jobs picked up with less than
# 3 days to go were late, and so were all 36 that hadn't arrived with 12 hours to go. Trip times barely depend on the
# route, and jobs that were merely taking longer than usual weren't late, so neither is used.
class AtRiskJobs
  TRIP_NEEDS = 3.days
  ARRIVE_BEFORE = 12.hours

  # Returns each job with the reason it is at risk.
  def call
    not_picked_up.index_with { |job| not_picked_up_reason(job) }.merge(not_arrived.index_with { |job| not_arrived_reason(job) })
  end

  private

  def not_picked_up
    Job.scheduled.where(promised_at: Time.current...TRIP_NEEDS.from_now).includes(:pilot)
  end

  def not_arrived
    due = Job.in_transit.where(promised_at: Time.current..).where.not(id: JobEvent.arrived.select(:job_id))
    due.where(promised_at: ...ARRIVE_BEFORE.from_now).or(due.where("jobs.promised_at < jobs.picked_up_at + INTERVAL ? SECOND", TRIP_NEEDS.to_i))
  end

  def not_picked_up_reason(job)
    carrying = job.pilot_carrying.map(&:reference)
    busy = " #{job.pilot.name} is still flying #{carrying.to_sentence}." if carrying.any?
    "#{promised(job)}, less than 3 days away, and not picked up yet.#{busy}"
  end

  def not_arrived_reason(job)
    return "#{promised(job)}, less than 12 hours away, and hasn't arrived." if job.promised_at < ARRIVE_BEFORE.from_now

    "#{promised(job)}, but picked up less than 3 days before that, and hasn't arrived."
  end

  def promised(job)
    "Promised for #{job.promised_at.strftime('%-d %b %Y, %H:%M')}"
  end
end
