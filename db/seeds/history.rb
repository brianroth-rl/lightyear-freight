require_relative "generator"

module Seeds
  # Adds two years of older jobs to the company that Generator builds. It only adds, so it is
  # safe to run on a database that is already in use.
  #
  # `plan` decides everything without touching the database, including what really happened on
  # each job. That truth is the answer key for labelling notes. `call` saves the rest of it.
  class History
    RANDOM_SEED = 4242
    JOB_COUNT = 1_000
    NOTE_RATE = 0.75
    PROBLEM_NOTE_RATE = 0.9
    BILLED_EVENT_RATE = 0.06
    BAD_STATION_RATE = 0.1
    LATE_RATE = 0.08
    THIS_YEAR_ENDS = 358
    LAST_YEAR = (372..722)
    ORDINARY_NEWEST = 130
    ORDINARY_MAX_MASS = 400
    UNLOADING_HOURS = 1

    Entry = Data.define(:job, :events, :notes, :invoice, :lines, :truth, :templates, :noted)

    def self.settings
      YAML.load_file(Generator::DATA_DIR.join("history.yml"))
    end

    # Customer name => planted settings, including the right answer.
    def self.planted
      settings.fetch("customers").index_by { |customer| customer.fetch("name") }
    end

    def self.loaded?
      Job.exists?(reference: "LF-0001")
    end

    def initialize(today: Date.current)
      @today = today
      @settings = self.class.settings
      @planted = self.class.planted
    end

    def call
      entries = plan
      ActiveRecord::Base.transaction { save(entries) }
      entries.size
    end

    def plan
      @random = Random.new(RANDOM_SEED)
      @customers = Customer.order(:id).to_a
      @pilots = Pilot.order(:id).to_a
      @systems = @customers.map(&:home_system).uniq
      @cargo = YAML.load_file(Generator::DATA_DIR.join("cargo.yml"))
      @ordinary_notes = YAML.load_file(Generator::DATA_DIR.join("ordinary_notes.yml"))

      drafts = job_counts.flat_map { |customer, counts| drafts_for(customer, *counts) }
      # Oldest first, so the references follow the dates.
      drafts.sort_by { |draft| [-draft[:days_ago], draft[:customer].id] }.each_with_index.map do |draft, index|
        entry(draft, format("LF-%04d", index + 1))
      end
    end

    private

    attr_reader :today, :random, :settings

    # Planted customers have set numbers. The rest share what is left as evenly as possible.
    def job_counts
      planted, ordinary = @customers.partition { |customer| @planted.key?(customer.name) }
      left = JOB_COUNT - planted.sum { |customer| @planted[customer.name]["jobs"].sum }
      counts = planted.index_with { |customer| @planted[customer.name]["jobs"] }
      ordinary.each_with_index do |customer, index|
        total = (left / ordinary.size) + (index < left % ordinary.size ? 1 : 0)
        this_year = (total * 0.4).round
        counts[customer] = [this_year, total - this_year]
      end
      counts
    end

    def drafts_for(customer, this_year, last_year)
      plant = @planted.fetch(customer.name, {})
      days = spread(plant.fetch("newest", ORDINARY_NEWEST)..THIS_YEAR_ENDS, this_year) + spread(LAST_YEAR, last_year)
      drafts = days.map { |days_ago| { customer:, plant:, days_ago:, one_offs: [] } }

      plant.fetch("one_offs", []).each { |note| nearest(drafts, note["days_ago"])[:one_offs] << note }
      nearest(drafts, plant["disaster"]["days_ago"])[:disaster] = plant["disaster"] if plant["disaster"]
      drafts
    end

    # Evenly spaced days with some wobble, so every part of the year has jobs.
    def spread(range, count)
      step = (range.last - range.first).to_f / count
      Array.new(count) { |index| (range.first + (step * (index + random.rand))).round }
    end

    def nearest(drafts, days_ago)
      drafts.min_by { |draft| (draft[:days_ago] - days_ago).abs }
    end

    def entry(draft, reference)
      customer, plant = draft.values_at(:customer, :plant)
      destination = destination_for(customer, plant)
      happening = draft[:disaster] ? disaster(draft[:disaster]) : happening_for(draft, destination)
      pilot = pick(@pilots)
      mass = random.rand(2..plant.fetch("max_mass", ORDINARY_MAX_MASS))
      pilot = Generator.pilot_for(mass, picked: pilot, pilots: @pilots, number: reference[/\d+/].to_i)
      job = {
        reference:, customer_id: customer.id, pilot_id: pilot.id, origin: customer.home_system, destination:,
        cargo: pick(@cargo), mass_tonnes: mass, status: "delivered",
        quoted_price: ((800 + (mass * 12) + random.rand(0..600)) / 50) * 50
      }
      times = times_for(draft[:days_ago], happening)
      job.merge!(times.slice(:picked_up_at, :promised_at, :delivered_at))

      templates = templates_for(draft, happening)
      names = { pilot: pilot.name, ship: pilot.ship_name, contact: customer.contact_name, origin: job[:origin], destination: }
      Entry.new(
        job:, events: events_for(job, times), notes: notes_for(templates, happening, names, job),
        invoice: invoice_for(job, customer, happening), lines: lines_for(job, happening), truth: happening[:truth],
        templates:, noted: happening[:note].nil? || templates.include?(happening[:note])
      )
    end

    def destination_for(customer, plant)
      chosen = plant["destination"]
      return chosen["name"] if chosen && random.rand < chosen["share"]

      bad = settings["bad_station"]["name"]
      return bad if customer.home_system != bad && random.rand < BAD_STATION_RATE

      pick(@systems - [customer.home_system, bad])
    end

    # What went wrong on the job, if anything: how long it took, what to bill and what to write down.
    def happening_for(draft, destination)
      problem = draft[:plant].fetch("problems", []).find { |candidate| draft[:days_ago].between?(candidate["to"], candidate["from"]) }
      pays_late = problem&.fetch("pays_late", nil)
      happening =
        if problem && random.rand < problem["rate"]
          wait(problem, draft[:plant]["notes"])
        elsif problem.nil? && destination == settings["bad_station"]["name"] && random.rand < settings["bad_station"]["rate"]
          wait(settings["bad_station"].merge("event" => "waiting", "cause" => "station"), settings["bad_station"]["notes"])
        elsif draft[:plant].empty? && random.rand < BILLED_EVENT_RATE
          billed_event(pick(settings["billed_events"]))
        else
          { gap: random.rand(30..80) / 60.0, late: draft[:plant].empty? && random.rand < LATE_RATE }
        end
      happening.merge(days_late: pays_late && random.rand(Range.new(*pays_late)))
    end

    def wait(problem, notes)
      hours = pick(problem["hours"])
      amount = FeeSchedule.price("docking_wait", hours).amount
      {
        gap: hours + UNLOADING_HOURS, note: pick(notes), hours:,
        charge: (["docking_wait", amount] if amount.positive? && problem.fetch("bill", true)),
        truth: { "event" => problem["event"], "cause" => problem["cause"], "quantity" => hours }
      }
    end

    def billed_event(event)
      quantity = event["hours"] || event["quantity"]
      {
        gap: event["gap"] || (event["hours"] + UNLOADING_HOURS), note: event, hours: event["hours"],
        charge: [event["charge_type"], FeeSchedule.price(event["charge_type"], quantity).amount],
        truth: { "event" => event["event"], "cause" => event["cause"], "quantity" => quantity }
      }
    end

    # Nobody wrote down what happened, so there is nothing to label.
    def disaster(note)
      { gap: note["gap"], note: }
    end

    def times_for(days_ago, happening)
      delivered_at = at(today - days_ago, random.rand(9..20), random.rand(0..59))
      arrived_at = delivered_at - (happening[:gap] * 60).round.minutes
      picked_up_at = at(arrived_at.to_date - random.rand(2..5), random.rand(6..16))
      promised_on = happening[:late] ? delivered_at.to_date - random.rand(1..2) : delivered_at.to_date + 1
      { picked_up_at:, arrived_at:, delivered_at:, promised_at: at(promised_on, 18) }
    end

    def events_for(job, times)
      [
        ["picked_up", "Loaded at #{job[:origin]}", times[:picked_up_at]],
        ["arrived", "Arrived at #{job[:destination]}", times[:arrived_at]],
        ["delivered", "Delivered and signed for", times[:delivered_at]]
      ].map { |kind, description, occurred_at| { kind:, description:, occurred_at: } }
    end

    def templates_for(draft, happening)
      templates = draft[:one_offs].dup
      if happening[:note]
        # Nobody writes everything down, but a disaster or a bill always leaves a note.
        templates.unshift(happening[:note]) if happening[:charge] || draft[:disaster] || random.rand < PROBLEM_NOTE_RATE
      elsif templates.empty? && random.rand < NOTE_RATE
        templates << pick(@ordinary_notes.fetch(happening[:late] ? "late" : "routine"))
      end
      templates
    end

    def notes_for(templates, happening, names, job)
      details = names.merge(hours: settings["hours"][happening[:hours]])
      templates.each_with_index.map do |template, index|
        source = template["source"]
        {
          source:, author_name: source == "pilot" ? names[:pilot] : "Dispatch desk",
          body: format(template["body"], details).then { |body| body[0].upcase + body[1..] }.gsub(/([.!?] )([a-z])/) { ::Regexp.last_match(1) + ::Regexp.last_match(2).upcase },
          recorded_at: job[:delivered_at] + (index + 1).hours
        }
      end
    end

    # Everything here was paid in the end, so the home page stays about today.
    def invoice_for(job, customer, happening)
      issued_on = job[:delivered_at].to_date + 1
      due_on = issued_on + customer.payment_terms_days
      paid_on = due_on + (happening[:days_late] || random.rand(-10..4))
      { number: job[:reference].sub("LF", "INV"), issued_on:, due_on:, paid_on: paid_on.clamp(issued_on, today - 1) }
    end

    def lines_for(job, happening)
      lines = [{ charge_type: "freight", description: "Freight, #{job[:origin]} to #{job[:destination]}", amount: job[:quoted_price] }]
      if happening[:charge]
        charge_type, amount = happening[:charge]
        lines << { charge_type:, description: charge_type.humanize, amount: }
      end
      lines
    end

    # Saved in bulk: one at a time, this is several thousand inserts. The specs check that every
    # record is valid.
    # rubocop:disable Rails/SkipsModelValidations
    def save(entries)
      Job.insert_all!(entries.map(&:job))
      job_ids = Job.where(reference: entries.map { |entry| entry.job[:reference] }).pluck(:reference, :id).to_h
      with_job = ->(entry, row) { row.merge(job_id: job_ids.fetch(entry.job[:reference])) }

      JobEvent.insert_all!(entries.flat_map { |entry| entry.events.map { |row| with_job.call(entry, row) } })
      Note.insert_all!(entries.flat_map { |entry| entry.notes.map { |row| with_job.call(entry, row) } })
      Invoice.insert_all!(entries.map { |entry| with_job.call(entry, entry.invoice) })
      invoice_ids = Invoice.where(number: entries.map { |entry| entry.invoice[:number] }).pluck(:number, :id).to_h
      InvoiceLine.insert_all!(entries.flat_map do |entry|
        entry.lines.map { |row| row.merge(invoice_id: invoice_ids.fetch(entry.invoice[:number])) }
      end)
    end
    # rubocop:enable Rails/SkipsModelValidations

    def at(date, hour, minute = 0)
      date.in_time_zone.change(hour:, min: minute)
    end

    def pick(list)
      list.sample(random:)
    end
  end
end
