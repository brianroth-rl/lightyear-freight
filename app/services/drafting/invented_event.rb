module Drafting
  # Picks something that could have happened on a job, for a note that nobody has typed anything in. Ruby makes it up, so the
  # hours and amounts are always possible, and Claude only words it. The choices are in config/draft_events.yml.
  class InventedEvent
    EVENTS = YAML.load_file(Rails.root.join("config/draft_events.yml")).freeze

    # The rest of the time nothing much happens.
    BILLABLE = 0.3
    TROUBLE = 0.2
    # These notes exist because something happened.
    ALWAYS = %w[delay cancel].freeze
    AT_THE_END = %w[deliver delivered].freeze

    def initialize(note, step: nil, random: Random.new)
      @note = note
      @job = note.job
      @step = step
      @random = random
    end

    # A sentence with the facts, or nil if nothing much happened.
    def call
      kind = kind_of_event or return

      event = possible(kind).sample(random: @random)
      event && format(event.fetch("fact"), places.merge(amounts(event)))
    end

    private

    def kind_of_event
      chance = @random.rand
      chance *= BILLABLE + TROUBLE if moment.in?(ALWAYS)
      kind = if chance < BILLABLE then "billable"
             elsif chance < BILLABLE + TROUBLE then "trouble"
             end
      kind && possible(kind).empty? ? "trouble" : kind
    end

    def possible(kind)
      EVENTS.fetch(kind).select do |event|
        event.fetch("at").include?(moment) && (event["from"].nil? || event["from"].include?(@note.source)) && fits?(event)
      end
    end

    def fits?(event)
      shortest = event["needs_hours"] || event["hours"]&.first || (event["days"]&.first.to_i * 24)
      free_hours >= shortest
    end

    def amounts(event)
      {
        hours: event["hours"] && draw(event["hours"], free_hours), days: event["days"] && draw(event["days"], free_hours / 24),
        credits: event["credits"] && draw(event["credits"]).round(-1)
      }
    end

    def draw(range, most = nil)
      @random.rand(range.first..[range.last, most].compact.min)
    end

    def places
      { origin: @job.origin, destination: @job.destination }
    end

    # The step being recorded, or how far the job has got.
    def moment
      return @step.name if @step
      return "cancel" if @job.cancelled?

      @job.in_transit? ? "flying" : @job.status
    end

    # Whole hours since the last thing that was recorded, so two waits can't overlap. At the destination, the flight is left out.
    def free_hours
      @free_hours ||= begin
        done_at = @step&.occurred_at || @job.delivered_at || Time.current
        since = latest_before(done_at)
        since ? [((done_at - since) / 1.hour).floor, 0].max : 0
      end
    end

    def latest_before(time)
      return PilotPlan.reaches(@job) || @job.created_at if @job.scheduled?

      events = @job.events.reject(&:delivered?).map(&:occurred_at)
      latest = [*events, *@job.notes.select(&:persisted?).map(&:recorded_at)].select { |at| at <= time }.max
      moment.in?(AT_THE_END) ? [latest, soonest_arrival].compact.max : latest
    end

    # Arrivals aren't recorded, so this is the earliest the ship could have got there.
    def soonest_arrival
      @job.picked_up_at && (@job.picked_up_at + ((@job.travel_hours || PilotPlan::USUAL_HOURS) * Simulator::Trip::SPEED.first).hours)
    end
  end
end
