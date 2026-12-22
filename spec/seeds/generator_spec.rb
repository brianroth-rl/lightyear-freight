require "rails_helper"
require Rails.root.join("db/seeds/generator")

RSpec.describe Seeds::Generator do
  let(:today) { Date.new(2026, 12, 19) }
  let(:everything) { [InvoiceLine, Invoice, Note, JobEvent, Job, Pilot, Item, Account, Lane, Destination] }

  before { travel_to(today.in_time_zone.change(hour: 9)) }

  def snapshot(jobs = Job.all)
    jobs.includes(:customer, :seller, :pilot, :notes, :events, invoice: :lines).order(:reference).map do |job|
      [
        job.attributes.except("id", "customer_id", "seller_id", "pilot_id", "created_at", "updated_at"),
        job.customer.name, job.seller.name, job.pilot.name, job.notes.map(&:body),
        job.events.map { |event| [event.kind, event.occurred_at] }, job.invoice&.paid_on, job.invoice&.lines&.map(&:amount)
      ]
    end
  end

  it "builds exactly the same company every time, and the same recent jobs without the older ones", :aggregate_failures do
    described_class.new(today:).call
    first = snapshot
    recent = snapshot(Job.where(reference: "LF-1001"..))
    everything.each(&:delete_all)
    described_class.new(today:).call
    expect(snapshot == first).to be(true)

    everything.each(&:delete_all)
    described_class.new(today:, older: false).call
    expect(snapshot == recent).to be(true)
  end

  context "with two years of jobs" do
    before { described_class.new(today:).call }

    let(:jobs) { Job.includes(:customer, :seller, :pilot, :notes, :events, invoice: :lines).order(:reference).to_a }

    it "gives every scheduled job a pilot who can get there and deliver it in time" do
      plans = Pilot.all.flat_map { |pilot| PilotPlan.new(pilot, now: today.in_time_zone.change(hour: 9)).stops }
      expect(plans.size).to eq(Job.scheduled.count)
      expect(plans).to all(satisfy { |stop| stop.pickup_at == stop.job.planned_pickup_at && stop.done_at <= stop.job.promised_at })
    end

    it "creates the company described in the spec", :aggregate_failures do
      expect([Account.count, Account.selling.count, Item.count, Pilot.count]).to eq([40, 12, 52, 10])
      expect(Job.group(:status).count).to eq("delivered" => 1_155, "in_transit" => 8, "scheduled" => 20, "cancelled" => 2)
      expect(Job.distinct.pluck(:cargo)).to match_array(Item.pluck(:name))
      expect(Job.distinct.pluck(:destination)).to match_array(Destination.pluck(:name))
      expect(Job.minimum(:delivered_at)).to be_between(2.years.ago, 23.months.ago)
    end

    it "makes only sound records", :aggregate_failures do
      expect(jobs.reject(&:valid?).map(&:reference)).to be_empty
      expect(jobs.flat_map { |job| job.notes + job.events + [job.invoice, *job.invoice&.lines].compact }.reject(&:valid?)).to be_empty
    end

    it "pairs each customer with what they buy, from the seller that has it", :aggregate_failures do
      buys = (described_class.customers + described_class.sellers).to_h { |entry| [entry["name"], entry["buys"]] }
      weights = described_class.items.values.reduce(:merge).transform_values { |item| item["load"] }
      items = Item.includes(:account).to_h { |item| [item.name, item.account] }
      expect(items.keys).to match_array(weights.keys)
      expect(Item.where(unit_weight_kg: nil)).to be_empty
      jobs.each do |job|
        expect(buys.fetch(job.customer.name)).to include(job.cargo), job.reference
        expect(job.seller).to eq(items.fetch(job.cargo)), job.reference
        expect(job.mass_tonnes).to be_between(*weights.fetch(job.cargo)), job.reference
        expect([job.origin, job.destination]).to eq([job.seller.home_system, job.customer.home_system]), job.reference
      end
    end

    it "follows the lanes, for the distance, the time and the price", :aggregate_failures do
      star_map = StarMap.new
      jobs.each do |job|
        route = star_map.route(job.origin, job.destination)
        expect(job).to have_attributes(distance_light_years: route.distance, route_stops: route.stops, travel_hours: route.travel_hours)
        expect(job.quoted_price).to be_within(350).of(1_100 + (job.mass_tonnes * 12) + job.distance_price), job.reference
      end
      # Leaves out the ones that had to wait, which have a charge or a note about it.
      waited = YAML.load_file(Rails.root.join("db/seeds/scenarios.yml")).pluck("reference")
      trips = jobs.select { |job| job.delivered? && !job.late? && waited.exclude?(job.reference) && job.invoice&.lines&.one? }
      expect(trips.size).to be > 900
      expect(trips.reject { |job| job.delivered_at - job.picked_up_at <= job.travel_hours.hours + 80.minutes }.map(&:reference)).to be_empty
    end

    it "gives each load to a pilot who may carry it, and never two at once", :aggregate_failures do
      types = described_class.items.flat_map { |type, items| items.keys.map { |name| [name, type] } }.to_h
      jobs.each do |job|
        type = types.fetch(job.cargo)
        expect(job.pilot.can_carry?(job.mass_tonnes)).to be(true), job.reference
        expect(described_class.permits.fetch(job.pilot.name)).to include(type), job.reference unless type == "general"
      end
      jobs.select(&:picked_up_at).group_by(&:pilot).each_value do |flights|
        flights.sort_by(&:picked_up_at).each_cons(2) do |one, following|
          expect(one.delivered_at).to be_present.and(be <= following.picked_up_at), "#{one.reference} and #{following.reference}"
        end
      end
      expect(Job.distinct.count(:pilot_id)).to eq(10)
    end

    it "keeps every timeline in order and in the past", :aggregate_failures do
      jobs.each do |job|
        times = job.events.sort_by(&:id).map(&:occurred_at)
        expect(times.any?).to be(job.in_transit? || job.delivered?), job.reference
        expect(times).to eq(times.sort), job.reference
        expect(times).to all(be <= Time.current)
        expect(times.last).to eq(job.delivered_at), job.reference if job.delivered?
      end
    end

    it "keeps the home page about recent jobs", :aggregate_failures do
      RuleChecks.new.call

      expect(Issue.open.joins(:job).where(jobs: { reference: ..."LF-1001" })).to be_empty
      expect(Issue.open.distinct.pluck(:kind)).to match_array(%w[late_job overdue_invoice missing_invoice])
    end

    it "fills in every name in the notes, and keeps the answer key out", :aggregate_failures do
      expect(Note.count).to be > 700
      expect(Note.where("body REGEXP ?", "%\\{|own_fault|already_billed|under_free_limit|docking_wait")).to be_empty
    end
  end

  context "with the recent jobs" do
    before { described_class.new(today:, older: false).call }

    let(:scenarios) { described_class.scenarios }

    it "gives every account details of its own, from before its first job", :aggregate_failures do
      details = %w[industry about contact_role phone address account_since]
      Account.find_each do |account|
        expect(account.attributes.slice(*details).values).to all(be_present), account.name
        expect(account.account_since).to be < (today - 2.years), account.name
      end
      expect(Account.distinct.count(:phone)).to eq(40)
      expect(Account.where.not(id: Account.selling).distinct.pluck(:home_system)).to match_array(Destination.pluck(:name))
      expect(Account.where.not(logo_url: nil).pluck(:logo_url)).to all(start_with("https://static.wikia.nocookie.net/starwars/"))
    end

    it "gives every pilot details of their own, from before their first job", :aggregate_failures do
      Pilot.find_each do |pilot|
        expect(pilot.attributes.values).to all(be_present), pilot.name
        expect(pilot.joined_on).to be < (today - 2.years), pilot.name
      end
      expect(Pilot.distinct.count(:call_sign)).to eq(10)
      expect(Pilot.where("ship_name LIKE '%light freighter'").pluck(:licence).uniq).to contain_exactly("Light freight", "Secure freight")
      expect(Pilot.where("ship_name LIKE '%shuttle'").pluck(:licence).uniq).to eq(["Passenger"])
      expect(Pilot.pluck(:phone) & Account.pluck(:phone)).to be_empty
    end

    it "plants 20 unbilled charges, five of each type, and 15 traps", :aggregate_failures do
      planted, traps = scenarios.partition { |scenario| scenario["expected"].any? }

      expect(planted.flat_map { |scenario| scenario["expected"].pluck("charge_type") }.tally)
        .to eq("docking_wait" => 5, "redelivery" => 5, "special_handling" => 5, "storage" => 5)
      expect(traps.size).to eq(15)
    end

    it "puts every marked job in the database, delivered and invoiced, and never bills a planted charge", :aggregate_failures do
      scenarios.each do |scenario|
        job = Job.find_by!(reference: scenario["reference"])
        expect(job).to be_delivered
        expect(job.customer.name).to eq(scenario["customer"])
        expect(job.notes.size).to eq(scenario["notes"].size)
        expect(job.invoice.lines.size).to eq(1 + scenario.fetch("invoice_lines", []).size)
        expect(job.delivered_at - job.picked_up_at).to be > scenario["gap_hours"].hours
        expect(job.events.map(&:kind)).to eq(%w[picked_up delivered])
      end
    end
  end
end
