# Where a pilot is, and when they can do each of their scheduled jobs. They fly empty from where one job ends to where the
# next one starts, and carry one job at a time.
#
# It reads the pilot's jobs once, so make a new one after changing any of them.
class PilotPlan
  # For jobs booked before we kept the travel time.
  USUAL_HOURS = 72

  # One scheduled job: where the pilot comes from, how many light-years they fly empty, and when they can pick it up and deliver it.
  Stop = Data.define(:job, :from, :empty, :pickup_at, :done_at)

  # Where a new job fits. `following` are the stops after it, which may have to start later.
  Placement = Data.define(:from, :empty, :pickup_at, :done_at, :following) do
    # Keeps the pilot's jobs in this order.
    def save_following
      following.each { |stop| stop.job.update!(planned_pickup_at: stop.pickup_at) }
    end
  end

  # `except` is a job or jobs to leave out, because they are being planned again.
  def initialize(pilot, star_map: StarMap.new, now: Time.current, except: nil)
    @star_map = star_map
    @now = now
    jobs = pilot.jobs.where.not(id: Array.wrap(except).map(&:id))
    @carrying = jobs.in_transit.max_by { |job| arrival(job) }
    @latest = jobs.delivered.order(:delivered_at, :id).last
    @waiting = jobs.scheduled.sort_by { |job| [job.planned_pickup_at || job.promised_at, job.id] }
  end

  # The job the pilot is flying, or nil.
  attr_reader :carrying

  # Where the pilot is, or is heading with a job. Nil if they have never flown for us.
  def place
    (carrying || @latest)&.destination
  end

  # When they got there, or should.
  def there_at
    carrying ? arrival(carrying) : @latest&.delivered_at
  end

  def stops
    @stops ||= follow(place, there_at, @waiting)
  end

  # The earliest a new job fits without making another job late, or later than it already was.
  def place_job(origin, destination, hours)
    (0..stops.size).each do |index|
      from, free_at = index.zero? ? [place, there_at] : [stops[index - 1].job.destination, stops[index - 1].done_at]
      empty = distance(from, origin)
      pickup_at = [free_at, @now].compact.max + flight(empty)
      done_at = pickup_at + (hours || USUAL_HOURS).hours
      before = stops.drop(index)
      after = follow(destination, done_at, before.map(&:job))
      next if after.zip(before).any? { |now, was| now.done_at > [was.job.promised_at, was.done_at].max }

      return Placement.new(from:, empty:, pickup_at:, done_at:, following: after)
    end
  end

  # When a job's pilot can be at its origin, flying straight there once they have delivered their last job and been given
  # this one. Nil if they have never flown for us, so could have been there all along.
  def self.reaches(job, star_map: StarMap.new)
    previous = Job.delivered.where(pilot_id: job.pilot_id).where.not(id: job.id).order(:delivered_at, :id).last or return

    empty = previous.destination == job.origin ? 0 : star_map.route(previous.destination, job.origin)&.distance.to_i
    there_from(previous.delivered_at, job, empty)
  end

  # Nobody sets off for a job before they are given it. Nil if we don't know when the pilot was free.
  def self.there_from(free_at, job, empty)
    return free_at if free_at.nil? || empty.zero?

    [free_at, job.pilot_assigned_at].compact.max + StarMap.flight_time(empty)
  end

  private

  def follow(from, free_at, jobs)
    jobs.map do |job|
      empty = distance(from, job.origin)
      earliest = self.class.there_from(free_at, job, empty)
      pickup_at = [job.planned_pickup_at, earliest, @now].compact.max
      stop = Stop.new(job:, from:, empty:, pickup_at:, done_at: pickup_at + (job.travel_hours || USUAL_HOURS).hours)
      from = job.destination
      free_at = stop.done_at
      stop
    end
  end

  def arrival(job)
    [job.picked_up_at + (job.travel_hours || USUAL_HOURS).hours, @now].max
  end

  # A place that isn't on the map counts as next door.
  def distance(from, to)
    return 0 if from.nil? || from == to

    @star_map.route(from, to)&.distance.to_i
  end

  def flight(light_years)
    StarMap.flight_time(light_years)
  end
end
