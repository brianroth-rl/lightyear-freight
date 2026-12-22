class Simulator
  # Books random jobs, so that every pilot has something to do for the next two weeks. After each job they rest for about as
  # long as it took, counting the empty flight before it, so they are busy about half the time.
  #
  # A job is drawn from its own number, so the same number always gives the same luck.
  class NewJob
    AHEAD = 14.days
    REST = (0.5..1.5)
    # How many orders to choose from, and how many to draw before settling for fewer.
    CHOICES = 8
    MOST_DRAWS = 100
    # With every this many light-years to fly empty, an order is half as likely to be chosen.
    HALF_AS_LIKELY = 10_000

    def initialize(star_map:)
      @star_map = star_map
      @trade = Trade.from_files(star_map:)
    end

    # When the pilot's next job should be booked, which may be in the past. Nil if they get none.
    # It goes by what was planned, not by how late things are running, so it doesn't matter when anybody asks.
    def due_at(pilot)
      return unless pilot.active? && @trade.open?

      last = last_job(pilot)
      last ? planned_end(last) - AHEAD : Time.zone.at(0)
    end

    # Adds a job to the end of the pilot's plan. Returns nil if there is nothing they can carry.
    def book(pilot, at)
      # So it can't take the same place in the plan as a booking the manager makes just now.
      pilot.with_lock do
        reference = Job.next_reference
        random = Random.new(Zlib.crc32("order #{reference}"))
        place, ready_at = ready(pilot, at, random.rand(REST))
        order, empty = choose(pilot, place, random)
        next if order.nil?

        pickup_at = (ready_at + StarMap.flight_time(empty)).change(sec: 0)
        Job.create!(
          **order, **tariff(order, at), reference:, pilot:, planned_pickup_at: pickup_at, pilot_assigned_at: at, created_at: at,
                                        promised_at: ((pickup_at + order[:travel_hours].hours).to_date + 1).in_time_zone.change(hour: 18)
        )
      end
    end

    private

    def last_job(pilot)
      jobs = pilot.jobs
      jobs.scheduled.max_by { |job| [planned_end(job), job.id] } || jobs.in_transit.max_by { |job| planned_end(job) } ||
        jobs.delivered.order(:delivered_at, :id).last
    end

    def planned_end(job)
      return job.delivered_at if job.delivered?

      started_at = job.picked_up_at || job.planned_pickup_at
      started_at ? started_at + hours(job) : job.promised_at
    end

    # Where the pilot will be after everything they have to do, and when they have rested.
    def ready(pilot, at, rest)
      plan = PilotPlan.new(pilot, star_map: @star_map, now: at)
      stop = plan.stops.last
      last = stop&.job || last_job(pilot)
      return [nil, at] if last.nil?

      took = hours(last) + (stop ? StarMap.flight_time(stop.empty) : 0)
      [last.destination, [(stop&.done_at || plan.there_at) + (took * rest), at].max]
    end

    def hours(job)
      (job.travel_hours || PilotPlan::USUAL_HOURS).hours
    end

    # Draws several orders, and picks one. Those that start near the pilot are more likely.
    def choose(pilot, place, random)
      @trade.random = random
      orders = []
      MOST_DRAWS.times do
        break if orders.size == CHOICES

        order = @trade.order
        orders << [order, empty_flight(place, order[:origin])] if @trade.may_carry?(pilot, order)
      end
      orders.max_by { |_, empty| random.rand**(2**(empty / HALF_AS_LIKELY.to_f)) }&.then { |order, empty| [by_quantity(order), empty] }
    end

    def empty_flight(place, origin)
      place.nil? || place == origin ? 0 : @star_map.route(place, origin).distance
    end

    # Customers order a round number of things, not a weight.
    def by_quantity(order)
      item = Item.find_by(account_id: order[:seller_id], name: order[:cargo])
      return order if item&.unit_weight_kg.nil?

      exact = (order[:mass_tonnes] * 1_000 / item.unit_weight_kg).floor
      quantity = [exact.floor(-[exact.digits.size - 2, 0].max), 1].max
      order.merge(quantity:, mass_tonnes: item.tons_for(quantity))
    end

    def tariff(order, at)
      rate = SystemCharge.amount_for(order[:destination], :tariff, on: at.to_date)
      { tariff_rate: rate, tariff_amount: rate && SystemCharge.tariff_for(order[:mass_tonnes], rate) }
    end
  end
end
