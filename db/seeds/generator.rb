require_relative "scheduling"
require_relative "trade"

module Seeds
  # Builds the same company every time, with two years of jobs. Only the dates move: they are counted back from
  # `today`, so there are always recent jobs, whenever you seed.
  #
  # Older jobs are LF-0001 to LF-1000, and were all paid for in the end, so the home page is about today. The
  # recent ones are LF-1001 to LF-1185, and include the 35 marked jobs in scenarios.yml.
  class Generator
    DATA_DIR = Rails.root.join("db/seeds")

    OLDER_COUNT = 1_000
    OLDER_PICKUPS = (145..728) # days ago
    RECENT_COUNT = 185
    RECENT_PICKUPS = (13..125)
    DELIVERED_THROUGH = 1157
    IN_TRANSIT_THROUGH = 1165

    CANCELLED = [1126, 1145].freeze
    NOT_INVOICED = [1131, 1140, 1149, 1153].freeze
    OVERDUE_IN_TRANSIT = [1159, 1162].freeze

    LATE_RATE = 0.1
    BILLED_RATE = 0.06
    NOTE_RATE = 0.75
    DOCKED_RATE = 0.6
    FORGETS_TO_PAY_RATE = 0.1
    UNLOADING_HOURS = 1

    Entry = Data.define(:job, :events, :notes, :invoice, :lines)

    class << self
      def scenarios
        load_data("scenarios")
      end

      def customers
        load_data("customers")
      end

      def sellers
        load_data("sellers")
      end

      def destinations
        load_data("destinations")
      end

      def items
        load_data("items")
      end

      # Pilot's name => the kinds of freight they have a permit for.
      def permits
        load_data("pilots").to_h { |entry| [entry.fetch("name"), entry.fetch("permits", [])] }
      end

      def pilots(today: Date.current)
        load_data("pilots").map do |entry|
          entry.except("joined_months_ago", "permits").merge("joined_on" => today << entry.fetch("joined_months_ago"))
        end
      end

      # Adds the sellers and items that are missing, sets every item's unit weight, and returns how many of each. Nothing here is random.
      def add_sellers(today: Date.current)
        before = [Account.count, Item.count]
        unit_weights = items.values.reduce(:merge).transform_values { |item| item.fetch("unit_kg") }
        sellers.each do |entry|
          seller = add_account(entry, today)
          entry.fetch("items").each { |name| seller.items.find_or_initialize_by(name:).update!(unit_weight_kg: unit_weights.fetch(name)) }
        end
        [Account.count - before.first, Item.count - before.last]
      end

      def add_account(entry, today)
        details = entry.except("name", "items", "orders", "buys", "account_for_months").merge(
          "account_since" => today << entry.fetch("account_for_months"),
          "contact_email" => "#{entry.fetch('contact_name').parameterize(separator: '.')}@#{entry.fetch('name').parameterize}.example"
        )
        Account.create_with(details).find_or_create_by!(name: entry.fetch("name"))
      end

      # Adds the lanes that are missing, and returns how many there were.
      def add_lanes
        ids = Destination.pluck(:name, :id).to_h
        pairs = load_data("lanes").map { |names| ids.fetch_values(*names).sort }
        missing = pairs - Lane.pluck(:from_id, :to_id)
        missing.each { |from_id, to_id| Lane.create!(from_id:, to_id:) }
        missing.size
      end

      def load_data(name)
        YAML.load_file(DATA_DIR.join("#{name}.yml"))
      end
    end

    # Without the older jobs it is much quicker, which most tests need.
    def initialize(today: Date.current, older: true)
      @today = today
      @older = older
    end

    # Star systems, lanes and pilots that are already there are left as they are.
    def call
      ActiveRecord::Base.transaction do
        self.class.destinations.each { |place| Destination.create!(place) unless Destination.exists?(name: place["name"]) }
        self.class.add_lanes
        self.class.pilots(today:).each { |pilot| Pilot.create!(pilot) unless Pilot.exists?(name: pilot["name"]) }
        self.class.add_sellers(today:)
        self.class.customers.each { |customer| self.class.add_account(customer, today) }
        save((@older ? older_jobs : []) + recent_jobs)
        Scheduling.new(permits: self.class.permits, items: self.class.items, now: at(today, 9)).call(Job.scheduled.to_a)
      end
    end

    private

    attr_reader :today, :random, :trade

    # Each part has its own random numbers, so the recent jobs are the same with or without the older ones.
    def start(seed)
      @random = Random.new(seed)
      buyers = self.class.customers + self.class.sellers.select { |seller| seller.key?("buys") }
      @trade = Trade.new(random:, buyers:, items: self.class.items, permits: self.class.permits)
      @accounts = Account.all.index_by(&:id)
    end

    def older_jobs
      start(4242)
      pickup_days(OLDER_PICKUPS, OLDER_COUNT).each_with_index.map do |day, index|
        delivered(format("LF-%04d", index + 1), day, paid: :always)
      end
    end

    def recent_jobs
      start(1977)
      scenarios = self.class.scenarios.index_by { |scenario| scenario.fetch("reference") }
      days = pickup_days(RECENT_PICKUPS, DELIVERED_THROUGH - 1000)
      (1001..(1000 + RECENT_COUNT)).map do |number|
        reference = "LF-#{number}"
        if CANCELLED.include?(number) then scheduled(reference, days[number - 1001], status: "cancelled")
        elsif number <= DELIVERED_THROUGH
          delivered(reference, days[number - 1001], scenario: scenarios[reference], paid: NOT_INVOICED.include?(number) ? :not_invoiced : :usually)
        elsif number <= IN_TRANSIT_THROUGH then in_transit(reference, overdue: OVERDUE_IN_TRANSIT.include?(number))
        else scheduled(reference, today + random.rand(1..8))
        end
      end
    end

    # Evenly spaced days, oldest first.
    def pickup_days(days_ago, count)
      Array.new(count) { |index| today - (days_ago.last - ((days_ago.last - days_ago.first) * index / (count - 1))) }
    end

    def scheduled(reference, pickup_on, status: "scheduled")
      order = trade.order
      job = order.merge(reference:, status:, pilot_id: trade.pilot_for(order).id, promised_at: promise(at(pickup_on, 16), order))
      Entry.new(job:, events: [], notes: [], invoice: nil, lines: [])
    end

    # Keeps asking until there is an order that somebody who isn't flying can take.
    def in_transit(reference, overdue:)
      order = pilot = picked_up_at = nil
      until pilot
        order = trade.order
        days_ago = overdue ? (order[:travel_hours] / 24.0).ceil + 2 : random.rand(1..2)
        picked_up_at = at(today - days_ago, random.rand(6..16))
        pilot = trade.free_pilot_for(order, picked_up_at)
      end
      trade.busy_until(pilot, 1.year.from_now)
      job = order.merge(
        reference:, status: "in_transit", pilot_id: pilot.id, picked_up_at:,
        promised_at: overdue ? at(today - 1, 18) : promise(picked_up_at, order)
      )
      Entry.new(job:, events: [event(:picked_up, "Loaded at #{job[:origin]}", picked_up_at)], notes: [], invoice: nil, lines: [])
    end

    def delivered(reference, day, paid:, scenario: nil)
      order = trade.order(customer: scenario&.fetch("customer"), item: scenario&.fetch("cargo"))
      pilot, picked_up_at = trade.pick_up(order, at(day, random.rand(6..16)))
      happening = scenario ? marked(scenario) : ordinary
      times = times_for(order, picked_up_at, happening)
      trade.busy_until(pilot, times[:delivered_at])

      job = order.merge(reference:, status: "delivered", pilot_id: pilot.id, picked_up_at:, **times.slice(:promised_at, :delivered_at))
      invoice = invoice_for(job, paid) unless paid == :not_invoiced
      Entry.new(
        job:, events: events_for(job, times, happening), notes: notes_for(job, pilot, happening[:notes]),
        invoice:, lines: invoice ? lines_for(job, happening[:charges]) : []
      )
    end

    # What happened on a job: the hours between arriving and delivering, the notes, and the charges on the invoice.
    def marked(scenario)
      { gap: scenario["gap_hours"], arrived_hour: scenario["arrived_hour"] || random.rand(6..10), notes: scenario["notes"],
        charges: scenario.fetch("invoice_lines", []) }
    end

    def ordinary
      return billed(pick(everyday_notes.fetch("billed"))) if random.rand < BILLED_RATE

      late = random.rand < LATE_RATE
      templates = everyday_notes.fetch(late ? "late" : "routine")
      notes = random.rand < NOTE_RATE ? [pick(templates)] : []
      { gap: random.rand(30..80) / 60.0, late:, notes:, charges: [], docked: random.rand < DOCKED_RATE }
    end

    def billed(note)
      charge_type, quantity = note.values_at("charge_type", "quantity")
      charge = { charge_type:, description: charge_type.humanize, amount: FeeSchedule.price(charge_type, quantity).amount }
      { gap: note["gap"] || (quantity + UNLOADING_HOURS), notes: [note], charges: [charge] }
    end

    # A trip takes a little less than its travel time, unless it is late.
    def times_for(order, picked_up_at, happening)
      promised_at = promise(picked_up_at, order)
      arrived_at = picked_up_at + (order[:travel_hours] * random.rand(0.8..0.97) * 60).round.minutes
      arrived_at = arrived_at.change(hour: happening[:arrived_hour]) if happening[:arrived_hour]
      arrived_at = promised_at + random.rand(240..2400).minutes if happening[:late]
      delivered_at = arrived_at + (happening[:gap] * 60).round.minutes
      # When the cargo has to wait, a new time is agreed.
      promised_at = at(delivered_at.to_date + 1, 18) if delivered_at > promised_at && !happening[:late]
      { arrived_at:, delivered_at:, promised_at: }
    end

    # The travel time, and then until the evening of the next day.
    def promise(picked_up_at, order)
      at((picked_up_at + order[:travel_hours].hours).to_date + 1, 18)
    end

    def events_for(job, times, happening)
      [
        event(:picked_up, "Loaded at #{job[:origin]}", job[:picked_up_at]),
        (event(:delayed, "Running behind schedule", job[:picked_up_at] + 30.hours) if happening[:late]),
        event(:arrived, "Arrived at #{job[:destination]}", times[:arrived_at]),
        # Many pilots forget to log docking. Where there was a wait it is never logged, so the waiting time can
        # only be found by reading the notes.
        (event(:docked, "Docked at #{job[:destination]}", times[:arrived_at] + random.rand(5..25).minutes) if happening[:docked]),
        event(:delivered, "Delivered and signed for", times[:delivered_at])
      ].compact
    end

    def event(kind, description, occurred_at)
      { kind: kind.to_s, description:, occurred_at: }
    end

    def notes_for(job, pilot, templates)
      customer, seller = @accounts.fetch_values(job[:customer_id], job[:seller_id])
      names = {
        pilot: pilot.name, ship: pilot.ship_name, contact: customer.contact_name, seller: seller.name,
        cargo: job[:cargo], origin: job[:origin], destination: job[:destination]
      }
      templates.each_with_index.map do |template, index|
        source = template.fetch("source")
        {
          source:, author_name: source == "pilot" ? pilot.name : "Dispatch desk",
          body: format(template.fetch("body"), names), recorded_at: job[:delivered_at] + (index + 1).hours
        }
      end
    end

    def invoice_for(job, paid)
      issued_on = job[:delivered_at].to_date + 1
      due_on = issued_on + @accounts.fetch(job[:customer_id]).payment_terms_days
      paid_on = [due_on + random.rand(-10..8), issued_on + 1].max
      forgets = random.rand < FORGETS_TO_PAY_RATE
      paid_on = nil if paid == :usually && (forgets || paid_on > today)
      { number: job[:reference].sub("LF", "INV"), issued_on:, due_on:, paid_on: }
    end

    def lines_for(job, charges)
      freight = { charge_type: "freight", description: "Freight, #{job[:origin]} to #{job[:destination]}", amount: job[:quoted_price] }
      [freight, *charges.map(&:symbolize_keys)]
    end

    # Saved in bulk: one at a time, this is several thousand inserts. The specs check that every record is valid.
    # rubocop:disable Rails/SkipsModelValidations
    def save(entries)
      blank = { picked_up_at: nil, delivered_at: nil }
      Job.insert_all!(entries.map { |entry| blank.merge(entry.job) })
      job_ids = Job.where(reference: entries.map { |entry| entry.job[:reference] }).pluck(:reference, :id).to_h
      with_job = ->(entry, row) { row.merge(job_id: job_ids.fetch(entry.job[:reference])) }

      JobEvent.insert_all!(entries.flat_map { |entry| entry.events.map { |row| with_job.call(entry, row) } })
      Note.insert_all!(entries.flat_map { |entry| entry.notes.map { |row| with_job.call(entry, row) } })
      invoiced = entries.select(&:invoice)
      Invoice.insert_all!(invoiced.map { |entry| with_job.call(entry, entry.invoice) })
      invoice_ids = Invoice.where(number: invoiced.map { |entry| entry.invoice[:number] }).pluck(:number, :id).to_h
      InvoiceLine.insert_all!(invoiced.flat_map do |entry|
        entry.lines.map { |row| row.merge(invoice_id: invoice_ids.fetch(entry.invoice[:number])) }
      end)
    end
    # rubocop:enable Rails/SkipsModelValidations

    def everyday_notes
      @everyday_notes ||= self.class.load_data("ordinary_notes")
    end

    def at(date, hour)
      date.in_time_zone.change(hour:)
    end

    def pick(list)
      list.sample(random:)
    end
  end
end
