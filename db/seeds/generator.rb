module Seeds
  # Builds the same company every time. Only the dates move: they are counted back from
  # `today`, so there are always recent jobs, whenever you seed.
  class Generator
    RANDOM_SEED = 1977
    JOB_COUNT = 185

    DELIVERED_THROUGH = 157
    IN_TRANSIT_THROUGH = 165
    FIRST_PICKUP_DAYS_AGO = 125
    LAST_DELIVERED_PICKUP_DAYS_AGO = 14

    CANCELLED = [1126, 1145].freeze
    NOT_INVOICED = [1131, 1140, 1149, 1153].freeze
    OVERDUE_IN_TRANSIT = [1159, 1162].freeze

    DATA_DIR = Rails.root.join("db/seeds")

    def self.scenarios
      YAML.load_file(DATA_DIR.join("scenarios.yml"))
    end

    # Every customer's name => the details on its page. Nothing here is random, so adding to it
    # doesn't change the rest of the company.
    def self.customer_profiles(today: Date.current)
      YAML.load_file(DATA_DIR.join("customers.yml")).to_h do |entry|
        [entry.fetch("name"), entry.except("name", "customer_for_months").merge("account_since" => today << entry.fetch("customer_for_months"))]
      end
    end

    # Adds the sellers and items that are missing, and returns how many of each. Nothing here is random either.
    def self.add_sellers(today: Date.current)
      before = [Account.count, Item.count]
      YAML.load_file(DATA_DIR.join("sellers.yml")).each do |entry|
        details = entry.except("name", "items", "account_for_months").merge(
          "account_since" => today << entry.fetch("account_for_months"),
          "contact_email" => "#{entry.fetch('contact_name').parameterize(separator: '.')}@#{entry.fetch('name').parameterize}.example"
        )
        seller = Account.create_with(details).find_or_create_by!(name: entry.fetch("name"))
        entry.fetch("items").each { |name| seller.items.find_or_create_by!(name:) }
      end
      [Account.count - before.first, Item.count - before.last]
    end

    def self.pilots(today: Date.current)
      YAML.load_file(DATA_DIR.join("pilots.yml")).map do |entry|
        entry.except("joined_months_ago").merge("joined_on" => today << entry.fetch("joined_months_ago"))
      end
    end

    def self.destinations
      YAML.load_file(DATA_DIR.join("destinations.yml"))
    end

    # Adds the lanes that are missing, and returns how many there were.
    def self.add_lanes
      ids = Destination.pluck(:name, :id).to_h
      pairs = YAML.load_file(DATA_DIR.join("lanes.yml")).map { |names| ids.fetch_values(*names).sort }
      missing = pairs - Lane.pluck(:from_id, :to_id)
      missing.each { |from_id, to_id| Lane.create!(from_id:, to_id:) }
      missing.size
    end

    # The pilot who was picked, or another whose license covers the load. The number decides who, instead of chance,
    # so the rest of the company stays the same.
    def self.pilot_for(mass, picked:, pilots:, number:)
      return picked if picked.can_carry?(mass)

      able = pilots.select { |pilot| pilot.can_carry?(mass) }
      able[number % able.size]
    end

    def initialize(today: Date.current)
      @today = today
      @random = Random.new(RANDOM_SEED)
    end

    def call
      ActiveRecord::Base.transaction do
        self.class.destinations.each { |destination| Destination.create!(destination) }
        self.class.add_lanes
        create_customers
        self.class.add_sellers(today:)
        @pilots = self.class.pilots(today:).map { |pilot| Pilot.create!(pilot) }
        (1..JOB_COUNT).each { |position| create_job(position) }
      end
    end

    private

    attr_reader :today, :random

    def create_customers
      @systems = load_data("systems")
      @customers = self.class.customer_profiles(today:).map do |name, profile|
        Account.create!(
          name:,
          home_system: pick(@systems),
          contact_email: "#{profile.fetch('contact_name').parameterize(separator: '.')}@#{name.parameterize}.example",
          payment_terms_days: pick([14, 30, 30, 45]),
          **profile
        )
      end
    end

    def create_job(position)
      number = 1000 + position
      reference = "LF-#{number}"
      scenario = scenarios[reference]
      job = build_job(reference, scenario)
      job.pilot = self.class.pilot_for(job.mass_tonnes, picked: job.pilot, pilots: @pilots, number:)

      if CANCELLED.include?(number)
        schedule(job, pickup_day(position))
        job.status = :cancelled
        job.save!
      elsif position <= DELIVERED_THROUGH
        deliver(job, pickup_day(position), scenario, invoiced: NOT_INVOICED.exclude?(number))
      elsif position <= IN_TRANSIT_THROUGH
        send_off(job, overdue: OVERDUE_IN_TRANSIT.include?(number))
      else
        schedule(job, today + random.rand(1..8))
        job.save!
      end
    end

    def build_job(reference, scenario)
      customer = pick(@customers)
      destination = pick(@systems - [customer.home_system])
      mass = random.rand(2..400)
      Job.new(
        reference:, customer:, destination:,
        pilot: pick(@pilots),
        origin: customer.home_system,
        cargo: scenario ? scenario.fetch("cargo") : pick(cargo),
        mass_tonnes: mass,
        quoted_price: ((800 + (mass * 12) + random.rand(0..600)) / 50) * 50
      )
    end

    def pickup_day(position)
      span = FIRST_PICKUP_DAYS_AGO - LAST_DELIVERED_PICKUP_DAYS_AGO
      today - (FIRST_PICKUP_DAYS_AGO - (span * (position - 1) / (DELIVERED_THROUGH - 1)))
    end

    def schedule(job, pickup_on)
      job.status = :scheduled
      job.promised_at = at(pickup_on + random.rand(4..7), 18)
    end

    # A pilot carries one job at a time, so each of these goes to somebody who isn't flying yet and can take the load.
    def send_off(job, overdue:)
      lighten(job) if least_able(job.mass_tonnes).empty?
      job.pilot = pick(least_able(job.mass_tonnes))
      flying << job.pilot
      picked_up_at = at(today - random.rand(3..4), random.rand(6..16))
      job.update!(
        status: :in_transit,
        picked_up_at:,
        promised_at: at(overdue ? today - 1 : today + random.rand(1..4), 18)
      )
      add_event(job, :picked_up, "Loaded at #{job.origin}", picked_up_at)
    end

    # The free pilots with the lowest limit that will do, which leaves the others for heavier loads.
    def least_able(mass)
      able = (@pilots - flying).select { |pilot| pilot.can_carry?(mass) }
      able.group_by { |pilot| pilot.weight_limit || Float::INFINITY }.min_by(&:first)&.last.to_a
    end

    # When everybody who could take the load is flying, makes it as heavy as somebody free can take, at 12 credits a ton less.
    def lighten(job)
      lighter = (@pilots - flying).map(&:weight_limit).max
      job.quoted_price -= (job.mass_tonnes - lighter) * 12 / 50 * 50
      job.mass_tonnes = lighter
    end

    def flying
      @flying ||= []
    end

    def deliver(job, pickup_on, scenario, invoiced:)
      late = scenario.nil? && random.rand < 0.13
      picked_up_at = at(pickup_on, random.rand(6..16))
      arrived_at = at(pickup_on + random.rand(2..5), scenario&.dig("arrived_hour") || random.rand(6..14))
      delivered_at = arrived_at + (scenario ? scenario.fetch("gap_hours").hours : random.rand(30..110).minutes)
      promised_on = late ? delivered_at.to_date - random.rand(1..2) : arrived_at.to_date + 1

      job.update!(status: :delivered, picked_up_at:, delivered_at:, promised_at: at(promised_on, 18))

      add_event(job, :picked_up, "Loaded at #{job.origin}", picked_up_at)
      add_event(job, :delayed, "Running behind schedule", picked_up_at + 30.hours) if late
      add_event(job, :arrived, "Arrived at #{job.destination}", arrived_at)
      # Many pilots forget to log docking. The marked jobs never have it, so the waiting
      # time can only be found by reading the notes.
      add_event(job, :docked, "Docked at #{job.destination}", arrived_at + random.rand(5..25).minutes) if scenario.nil? && random.rand < 0.6
      add_event(job, :delivered, "Delivered and signed for", delivered_at)

      add_notes(job, scenario, late:)
      add_invoice(job, scenario) if invoiced
    end

    def add_event(job, kind, description, occurred_at)
      job.events.create!(kind:, description:, occurred_at:)
    end

    def add_notes(job, scenario, late:)
      templates = scenario ? scenario.fetch("notes") : ordinary_note_templates(late)
      templates.each_with_index do |template, index|
        source = template.fetch("source")
        job.notes.create!(
          source:,
          author_name: source == "pilot" ? job.pilot.name : "Dispatch desk",
          body: format(template.fetch("body"), note_details(job)),
          recorded_at: job.delivered_at + (index + 1).hours
        )
      end
    end

    def ordinary_note_templates(late)
      return ordinary_notes.fetch("late").sample(random.rand(1..2), random:) if late

      ordinary_notes.fetch("routine").sample(random.rand(0..2), random:)
    end

    def note_details(job)
      {
        pilot: job.pilot.name, ship: job.pilot.ship_name, contact: job.customer.contact_name,
        origin: job.origin, destination: job.destination
      }
    end

    def add_invoice(job, scenario)
      issued_on = job.delivered_at.to_date + 1
      due_on = issued_on + job.customer.payment_terms_days
      invoice = job.create_invoice!(
        number: job.reference.sub("LF", "INV"), issued_on:, due_on:, paid_on: paid_on(issued_on, due_on)
      )
      invoice.lines.create!(
        charge_type: :freight,
        description: "Freight, #{job.origin} to #{job.destination}",
        amount: job.quoted_price
      )
      scenario&.fetch("invoice_lines", nil)&.each { |line| invoice.lines.create!(line) }
    end

    # Most customers pay around the due date. About one in ten forgets.
    def paid_on(issued_on, due_on)
      forgets = random.rand < 0.1
      date = [due_on - random.rand(-3..10), issued_on + 1].max
      date unless forgets || date > today
    end

    def at(date, hour)
      date.in_time_zone.change(hour:)
    end

    def pick(list)
      list.sample(random:)
    end

    def scenarios
      @scenarios ||= self.class.scenarios.index_by { |scenario| scenario.fetch("reference") }
    end

    def ordinary_notes
      @ordinary_notes ||= load_data("ordinary_notes")
    end

    def cargo
      @cargo ||= load_data("cargo")
    end

    def load_data(name)
      YAML.load_file(DATA_DIR.join("#{name}.yml"))
    end
  end
end
