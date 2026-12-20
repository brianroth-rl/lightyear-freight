module Pricing
  # What one delivered job cost us that its invoice didn't recover, in credits.
  class JobCost
    # These explain the whole gap between arriving and delivering, so it isn't counted as waiting too.
    EXPLAINS_THE_GAP = %w[redelivery storage].freeze
    PARTS = %i[waiting extra_work late_payment].freeze

    attr_reader :job, :events

    delegate :customer_id, :destination, to: :job

    # events are the label's accepted events, or an empty list if there is no label.
    def initialize(job, events)
      @job = job
      @events = events
    end

    def revenue
      billed.fetch("freight", job.quoted_price)
    end

    def total
      @total ||= PARTS.sum { |part| public_send(part) }
    end

    # What the job would still have cost us if we had billed everything the fee rules allow.
    def total_if_billed
      @total_if_billed ||= [waiting - unbilled_wait, 0].max + late_payment
    end

    def waiting
      @waiting ||= gap_explained? ? 0 : [(waited_hours * WAITING_RATE) - billed.fetch("docking_wait", 0), 0].max
    end

    def extra_work
      @extra_work ||= extra_events.sum { |event| unbilled(event) }
    end

    def late_payment
      @late_payment ||= job.invoice ? job.invoice.total * LATE_PAYMENT_RATE * days_late / LATE_PAYMENT_DAYS : 0
    end

    # Waiting and extra work by who caused it. Nobody is blamed if the notes don't say.
    def by_cause
      causes = Hash.new(0)
      causes[cause_of(wait_event)] += waiting
      extra_events.each { |event| causes[cause_of(event)] += unbilled(event) }
      causes
    end

    private

    def wait_event
      events.find { |event| event["what"] == "waiting" }
    end

    def extra_events
      events.reject { |event| event["what"] == "waiting" || ours?(event) }
    end

    def gap_explained?
      events.any? { |event| event["what"].in?(EXPLAINS_THE_GAP) } || ours?(wait_event)
    end

    def ours?(event)
      event.present? && event["cause"] == "us"
    end

    def cause_of(event)
      event && event["cause"].in?(%w[customer station]) ? event["cause"] : "unknown"
    end

    def unbilled_wait
      wait_event && !gap_explained? ? unbilled(wait_event) : 0
    end

    def unbilled(event)
      charge_type = event["what"] == "waiting" ? "docking_wait" : event["what"]
      [FeeSchedule.price(charge_type, event["quantity"] || timeline_quantity(charge_type)).amount - billed.fetch(charge_type, 0), 0].max
    end

    # Used when the notes give no hours or days.
    def timeline_quantity(charge_type)
      charge_type == "storage" ? waited_hours / 24 : waited_hours
    end

    def waited_hours
      arrived = job.events.find(&:arrived?)
      return 0.0 if arrived.nil?

      [((job.delivered_at - arrived.occurred_at) / 1.hour) - NORMAL_UNLOADING_HOURS, 0.0].max
    end

    def days_late
      [((job.invoice.paid_on || Date.current) - job.invoice.due_on).to_i, 0].max
    end

    def billed
      @billed ||= job.invoice&.lines.to_a.group_by(&:charge_type).transform_values { |lines| lines.sum(&:amount) }
    end
  end
end
