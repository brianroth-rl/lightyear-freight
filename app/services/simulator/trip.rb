class Simulator
  # What happens to a job between its pickup and its delivery. The same job always gets the same luck.
  class Trip
    LATE = 0.07
    BILLED = 0.06
    FORGOTTEN = 0.03
    # An ordinary trip takes a little less than its travel time.
    SPEED = (0.8..0.97)
    LATE_MINUTES = (240..2400)
    DELAY_REPORTED_AFTER = 30.hours
    # A late job arrives after its promised time, unless that is this long after it should have arrived anyway.
    MOST_TIME_TO_SPARE = 48.hours
    UNLOADING_MINUTES = (30..80)
    # Many pilots forget to log docking.
    DOCKED = 0.6
    DOCKING_MINUTES = (5..25)
    WAIT_UNLOADING_HOURS = 1
    NOTE = 0.75

    # Shared with the sample data. None of them are in the scoring answer key.
    def self.templates
      @templates ||= YAML.load_file(Rails.root.join("db/seeds/ordinary_notes.yml"))
    end

    def initialize(job)
      @job = job
      random = Random.new(Zlib.crc32("trip #{job.reference}"))
      # Always drawn in this order, so that one can't change another.
      @kind = kind_for(random.rand)
      @speed = random.rand(SPEED)
      @late_by = random.rand(LATE_MINUTES).minutes
      @unloading = random.rand(UNLOADING_MINUTES).minutes
      @docks = random.rand < DOCKED && !extra?
      @docking = random.rand(DOCKING_MINUTES).minutes
      @writes_note = random.rand < NOTE
      @template = self.class.templates.fetch(template_list).sample(random:)
    end

    attr_reader :kind

    # The name of the job's next step, and when it happens.
    def next_step
      name, at = step_after(@job.events.index_by(&:kind))
      [name, [at, *@job.events.map(&:occurred_at)].max]
    end

    # What gets written down with a step, as JobStep wants it.
    def note_for(name, time)
      written = name == "delay" || (name == "deliver" && (extra? || (kind == :ordinary && @writes_note)))
      return {} unless written

      source = @template.fetch("source")
      { source:, body: format(@template.fetch("body"), names), recorded_at: time, author_name: Note.new(job: @job, source:).usual_author }
    end

    # What a step changes besides the job's own progress.
    def finish(name, time)
      agree_new_time(time + time_at_destination) if name == "arrive" && extra?
      @job.invoice.lines.create!(charge) if name == "deliver" && kind == :billed
    end

    private

    def kind_for(chance)
      if chance < LATE then :late
      elsif chance < LATE + BILLED then :billed
      elsif chance < LATE + BILLED + FORGOTTEN then :forgotten
      else :ordinary
      end
    end

    # Something that should be charged for, whether or not we remember to.
    def extra?
      kind.in?(%i[billed forgotten])
    end

    def template_list
      { late: "late", ordinary: "routine" }.fetch(kind, "billed")
    end

    def step_after(done)
      arrived_at = done["arrived"]&.occurred_at
      if arrived_at.nil?
        return ["delay", @job.picked_up_at + DELAY_REPORTED_AFTER] if kind == :late && !done["delayed"]

        ["arrive", arrival]
      elsif @docks && !done["docked"]
        ["dock", arrived_at + @docking]
      else
        ["deliver", arrived_at + time_at_destination]
      end
    end

    def arrival
      travel = (@job.travel_hours || PilotPlan::USUAL_HOURS).hours
      return @job.picked_up_at + (travel * @speed) if kind != :late

      expected = @job.picked_up_at + travel
      promised = @job.promised_at.between?(expected, expected + MOST_TIME_TO_SPARE) ? @job.promised_at : expected
      promised + @late_by
    end

    def time_at_destination
      return @unloading unless extra?

      (@template["gap"] || (@template.fetch("quantity") + WAIT_UNLOADING_HOURS)).hours
    end

    # The cargo was there in time, but has to wait for the customer. So it isn't late.
    def agree_new_time(delivery)
      return unless @job.promised_at.between?(@job.events.reload.map(&:occurred_at).max, delivery)

      @job.update!(promised_at: (delivery.to_date + 1).in_time_zone.change(hour: 18))
    end

    def charge
      charge_type = @template.fetch("charge_type")
      { charge_type:, description: FeeSchedule.label(charge_type), amount: FeeSchedule.price(charge_type, @template.fetch("quantity")).amount }
    end

    def names
      {
        pilot: @job.pilot.name, ship: @job.pilot.ship_name, contact: @job.customer.contact_name, seller: @job.seller&.name || "the seller",
        cargo: @job.cargo, origin: @job.origin, destination: @job.destination
      }
    end
  end
end
