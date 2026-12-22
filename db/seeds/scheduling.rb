module Seeds
  # Gives scheduled jobs a pilot, a planned pickup and a promised time that fit together, with the empty flights in between.
  # After each job a pilot rests for about as long as it took, so they are busy about half the time.
  class Scheduling
    REST = (0.5..1.5)

    # permits are each pilot's name => the kinds of freight they may carry.
    def initialize(permits:, items:, now: Time.current)
      @permits = permits
      @types = items.flat_map { |type, details| details.keys.map { |name| [name, type] } }.to_h
      @now = now
      @star_map = StarMap.new
    end

    # Plans the jobs in the order they were promised, after anything else their pilots have to do. A promised time only
    # changes if it can't be met. Returns how many got a different pilot, and how many a later time.
    def call(jobs)
      ends = Pilot.active.order(:id).index_with { |pilot| last_stop(pilot, jobs) }
      before = jobs.to_h { |job| [job.id, [job.pilot_id, job.promised_at]] }
      jobs.sort_by { |job| [job.promised_at, job.id] }.each { |job| plan(job, ends) }
      [jobs.count { |job| job.pilot_id != before[job.id].first }, jobs.count { |job| job.promised_at != before[job.id].last }]
    end

    private

    # Where a pilot is after what they already have to do, and when they are ready to leave again.
    def last_stop(pilot, jobs)
      plan = PilotPlan.new(pilot, star_map: @star_map, now: @now, except: jobs)
      kept = plan.stops.last
      kept ? [kept.job.destination, kept.done_at] : [plan.place, [plan.there_at, @now].compact.max]
    end

    def plan(job, ends)
      able = ends.keys.select { |pilot| may_carry?(pilot, job) }
      pilot = able.min_by { |candidate| pickup(job, *ends[candidate]) }
      pickup_at = pickup(job, *ends[pilot])
      done_at = pickup_at + job.travel_hours.hours
      promised_at = done_at > job.promised_at ? (done_at.to_date + 1).in_time_zone.change(hour: 18) : job.promised_at
      job.update!(pilot:, planned_pickup_at: pickup_at, promised_at:, pilot_assigned_at: @now)
      rest = (done_at - ends[pilot].last) * Random.new(job.reference.delete("^0-9").to_i).rand(REST)
      ends[pilot] = [job.destination, (done_at + rest).change(sec: 0)]
    end

    def pickup(job, place, ready_at)
      ready_at + StarMap.flight_time(place ? @star_map.route(place, job.origin).distance : 0)
    end

    def may_carry?(pilot, job)
      type = @types.fetch(job.cargo)
      pilot.can_carry?(job.mass_tonnes) && (type == "general" || @permits.fetch(pilot.name, []).include?(type))
    end
  end
end
