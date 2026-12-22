require "rails_helper"
require Rails.root.join("db/seeds/generator")

RSpec.describe Seeds::Generator do
  let(:today) { Date.new(2026, 12, 19) }

  def snapshot
    Job.includes(:customer, :pilot, :notes, :events, invoice: :lines).order(:reference).map do |job|
      [
        job.attributes.except("id", "customer_id", "pilot_id", "created_at", "updated_at"),
        job.customer.name, job.customer.contact_name, job.pilot.name, job.pilot.ship_name,
        job.notes.map(&:body), job.events.map { |event| [event.kind, event.occurred_at] },
        job.invoice&.paid_on, job.invoice&.lines&.map(&:amount)
      ]
    end
  end

  def clear_everything
    [InvoiceLine, Invoice, Note, JobEvent, Job, Pilot, Item, Account, Lane, Destination].each(&:delete_all)
  end

  it "builds exactly the same company every time" do
    described_class.new(today:).call
    first = snapshot
    clear_everything
    described_class.new(today:).call

    expect(snapshot).to eq(first)
  end

  context "with the seeds loaded" do
    before do
      travel_to(today.in_time_zone.change(hour: 9))
      described_class.new(today:).call
    end

    let(:scenarios) { described_class.scenarios }

    it "creates the company described in the spec", :aggregate_failures do
      expect(Account.count).to eq(52)
      expect(Account.selling.count).to eq(12)
      expect(Item.count).to eq(52)
      expect(Pilot.count).to eq(10)
      expect(Job.count).to eq(185)
      expect(Job.distinct.count(:origin)).to be <= 12
    end

    it "gives each pilot one job in transit at most, and leaves somebody free", :aggregate_failures do
      expect(Job.in_transit.group(:pilot_id).count.values).to all(eq(1))
      expect(Job.in_transit.count).to eq(8)
      expect(Job.scheduled.count).to be > 10
    end

    it "gives every load to a pilot whose license covers it", :aggregate_failures do
      Job.includes(:pilot).find_each { |job| expect(job.pilot.can_carry?(job.mass_tonnes)).to be(true), "#{job.reference}, #{job.pilot.name}" }
      expect(Job.distinct.count(:pilot_id)).to eq(10)
    end

    it "gives every customer details of their own, from before their first job", :aggregate_failures do
      details = %w[industry about contact_role phone address employees account_since]
      buyers = Account.where.not(id: Account.selling)
      buyers.includes(:jobs).find_each do |customer|
        expect(customer.attributes.slice(*details).values).to all(be_present), customer.name
        expect(customer.account_since).to be < (today - 2.years), customer.name
      end
      expect(Account.distinct.count(:phone)).to eq(52)
      expect(buyers.distinct.count(:industry)).to be_between(5, 10)
    end

    it "gives every pilot details of their own, from before their first job", :aggregate_failures do
      Pilot.find_each do |pilot|
        expect(pilot.attributes.values).to all(be_present), pilot.name
        expect(pilot.joined_on).to be < (today - 2.years), pilot.name
      end
      expect(Pilot.distinct.count(:call_sign)).to eq(10)
      expect(Pilot.pluck(:phone) & Account.pluck(:phone)).to be_empty
    end

    it "plants 20 unbilled charges, five of each type, and 15 traps", :aggregate_failures do
      planted, traps = scenarios.partition { |scenario| scenario["expected"].any? }

      expect(planted.flat_map { |scenario| scenario["expected"].pluck("charge_type") }.tally)
        .to eq("docking_wait" => 5, "redelivery" => 5, "special_handling" => 5, "storage" => 5)
      expect(traps.size).to eq(15)
    end

    it "puts every marked job in the database, delivered and invoiced", :aggregate_failures do
      scenarios.each do |scenario|
        job = Job.find_by!(reference: scenario["reference"])
        expect(job).to be_delivered
        expect(job.notes.size).to eq(scenario["notes"].size)
        expect(job.invoice.lines.size).to eq(1 + scenario.fetch("invoice_lines", []).size)
      end
    end

    it "never bills a planted charge, which would make the answer key wrong", :aggregate_failures do
      planted = scenarios.select { |scenario| scenario["expected"].any? }
      lines = InvoiceLine.joins(invoice: :job).where(jobs: { reference: planted.pluck("reference") })

      expect(lines.size).to eq(20)
      expect(lines).to all(be_freight)
    end

    it "fills in every name in the notes", :aggregate_failures do
      expect(Note.count).to be > 100
      expect(Note.where("body LIKE ?", "%\\%{%")).to be_empty
    end

    it "keeps every timeline in order and in the past", :aggregate_failures do
      Job.includes(:events).find_each do |job|
        times = job.events.sort_by(&:id).map(&:occurred_at)
        expect(times).to be_present, job.reference unless job.scheduled? || job.cancelled?
        expect(times).to eq(times.sort), job.reference
        expect(times).to all(be <= Time.current)
      end
    end
  end
end
