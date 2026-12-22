require "rails_helper"
require Rails.root.join("db/seeds/generator")

RSpec.describe Simulator do
  include ActiveJob::TestHelper

  let(:start) { Time.utc(2026, 12, 19, 9) }
  let(:simulation) { Simulation.current }

  def snapshot
    ignored = %w[id job_id invoice_id created_at updated_at]
    Job.includes(:events, :notes, invoice: :lines).order(:reference).map do |job|
      [job, *job.events.sort_by(&:id), *job.notes.sort_by(&:id), job.invoice, *job.invoice&.lines&.sort_by(&:id)].compact.map { |record| record.attributes.except(*ignored) }
    end
  end

  # A job whose luck is the kind we want.
  def job_with(kind, **)
    number = (3_000..).find { |candidate| Simulator::Trip.new(build(:job, reference: "LF-#{candidate}", picked_up_at: start)).kind == kind }
    create(:job, reference: "LF-#{number}", travel_hours: 72, planned_pickup_at: start + 1.hour, promised_at: start + 4.days, **)
  end

  describe "the sample company" do
    before do
      travel_to(start)
      Seeds::Generator.new(today: start.to_date, older: false).call
      simulation.switch_on
    end

    # Does something, notes the result, and puts everything back.
    def outcome
      result = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        yield
        result = snapshot
        raise ActiveRecord::Rollback
      end
      travel_to(start)
      result
    end

    it "gives the same result every hour, in one jump, and after being interrupted", :aggregate_failures do
      jump = outcome do
        travel_to(start + 9.days)
        simulation.run
      end
      hourly = outcome do
        (1..(9 * 24)).each do |hour|
          travel_to(start + hour.hours)
          simulation.run
        end
      end
      expect(hourly == jump).to be(true)

      interrupted = outcome do
        travel_to(start + 9.days)
        saves = 0
        allow(JobStep).to receive(:new).and_wrap_original do |original, *args, **options|
          raise "power cut" if (saves += 1) == 12

          original.call(*args, **options)
        end
        expect { simulation.run }.to raise_error("power cut")
        expect(simulation.reload.simulated_through).to eq(start)
        simulation.run
        expect { simulation.run }.not_to(change { snapshot })
      end
      expect(interrupted == jump).to be(true)
    end

    it "flies everything that was scheduled, one job at a time, and gets paid", :aggregate_failures do
      travel_to(start + 2.months)
      simulation.run
      expect(simulation.problem).to be_nil
      expect(Job.in_progress).to be_empty
      expect(simulation.deliveries).to eq(28)
      expect(simulation.pickups).to eq(20)

      flown = Job.where(delivered_at: start..).includes(:events, :invoice).order(:picked_up_at)
      star_map = StarMap.new
      flown.group_by(&:pilot_id).each_value do |jobs|
        jobs.each_cons(2) do |before, after|
          empty = before.destination == after.origin ? 0 : star_map.route(before.destination, after.origin).distance
          expect(after.picked_up_at).to be >= (before.delivered_at + StarMap.flight_time(empty)).change(sec: 0)
        end
      end
      flown.each do |job|
        expect(job.events.sort_by(&:id).map(&:occurred_at)).to eq(job.events.map(&:occurred_at).sort)
        expect(job.invoice.issued_on).to eq(job.delivered_at.to_date)
        expect(job.invoice.paid_on).to be_nil.or(be > job.invoice.issued_on)
      end
      expect(Invoice.where(job: flown).where.not(paid_on: nil).count).to be > 10
    end
  end

  context "with a job of our own" do
    before do
      travel_to(start)
      simulation.switch_on
    end

    def run_after(time)
      travel_to(start + time)
      simulation.run
    end

    it "does nothing while it is off, and doesn't replay that time", :aggregate_failures do
      job = job_with(:ordinary)
      simulation.switch_off
      travel_to(start + 10.days)
      expect(simulation.run).to be(false)
      simulation.switch_on
      simulation.run
      expect(job.reload).to have_attributes(status: "in_transit", picked_up_at: start + 10.days)
    end

    it "picks up at the planned time and delivers a little early", :aggregate_failures do
      job = job_with(:ordinary)
      run_after(59.minutes)
      expect(job.reload).to be_scheduled
      run_after(5.days)
      expect(job.reload).to have_attributes(status: "delivered", picked_up_at: start + 1.hour)
      expect(job.delivered_at - job.picked_up_at).to be_between(72.hours * 0.8, (72.hours * 0.97) + 80.minutes)
      expect(simulation).to have_attributes(pickups: 1, deliveries: 1, payments: 0)
      expect(job.invoice.total).to eq(1_000)
    end

    it "arrives late with a delay on the timeline", :aggregate_failures do
      job = job_with(:late)
      run_after(8.days)
      expect(job.events.chronological.pluck(:kind)).to include("delayed")
      arrived = job.events.arrived.sole.occurred_at
      expect(arrived - job.promised_at).to be_between(4.hours, 40.hours)
      expect(job.notes.sole.recorded_at).to eq(start + 31.hours)
    end

    it "bills some extra charges, and forgets others", :aggregate_failures do
      billed = job_with(:billed)
      forgotten = job_with(:forgotten)
      run_after(12.days)
      expect(billed.invoice.lines.count).to eq(2)
      expect(forgotten.invoice.lines.sole).to be_freight
      [billed, forgotten].each do |job|
        expect(Simulator::Trip.templates.fetch("billed").pluck("source")).to include(job.notes.sole.source)
        expect(job.events.pluck(:kind)).not_to include("docked")
        expect(job.reload).not_to be_late
      end
    end

    it "carries on from what the manager recorded, and leaves a pilot who is away on the ground", :aggregate_failures do
      job = job_with(:ordinary)
      other = job_with(:late, pilot: create(:pilot, status: :grounded))
      travel_to(start + 2.hours)
      JobStep.new(job, "pick_up").save
      JobStep.new(job, "arrive").save
      run_after(4.hours)
      expect(job.reload).to be_delivered
      expect(job.events.arrived.count).to eq(1)
      expect(other.reload).to be_scheduled
    end

    it "carries on with the rest when one job can't move, and says so", :aggregate_failures do
      stuck = job_with(:ordinary)
      fine = job_with(:late)
      allow(JobStep).to receive(:new).and_wrap_original do |original, job, *args, **options|
        original.call(job, *args, **options).tap { |step| allow(step).to receive(:available?).and_return(false) if job == stuck }
      end
      run_after(2.hours)
      expect(fine.reload).to be_in_transit
      expect(simulation.problem).to include("#{stuck.reference}: Pick up. This job has moved on")
    end

    it "starts automatic reviews only for new deliveries", :aggregate_failures do
      AutoReviewSetting.current.update!(enabled: true)
      job_with(:billed)
      expect { run_after(1.month) }.not_to change(AutoReview, :count)

      job = create(:job, :in_transit, reference: "LF-9000", travel_hours: 72, picked_up_at: Time.current - 5.days, promised_at: 1.day.from_now)
      create(:job_event, job:, occurred_at: 1.hour.ago)
      travel_to(2.hours.from_now)
      expect { simulation.run }.to change(AutoReview, :count).by(1)
    end

    describe "payments" do
      # An invoice whose customer does or doesn't forget to pay.
      def invoice_that(forgets:, **)
        number = (3_000..).find { |n| Simulator::Payment.new(build(:invoice, number: "INV-#{n}", due_on: 1.year.from_now), since: start).at.nil? == forgets }
        create(:invoice, number: "INV-#{number}", **)
      end

      it "come around the due date, or not until there has been a reminder", :aggregate_failures do
        pays = invoice_that(forgets: false, issued_on: start.to_date, due_on: start.to_date + 14)
        forgets = invoice_that(forgets: true, issued_on: start.to_date, due_on: start.to_date + 14)
        run_after(60.days)
        expect(pays.reload.paid_on - pays.due_on).to be_between(-10, 8)
        expect(forgets.reload).not_to be_paid

        PaymentReminder.prepare(forgets)
        reminder = forgets.payment_reminders.sole
        reminder.revise({}, amount: forgets.total, send: true)
        run_after(70.days)
        expect(forgets.reload.paid_on - (start.to_date + 60)).to be_between(2, 7)
      end

      it "that should already have been made come after it was switched on, or need a reminder", :aggregate_failures do
        lately = invoice_that(forgets: false, issued_on: start - 30.days, due_on: start - 4.days)
        long_ago = create(:invoice, number: lately.number.next, issued_on: start - 60.days, due_on: start - 9.days)
        run_after(30.days)
        expect(lately.reload.paid_on).to be_between(start.to_date, start.to_date + 4)
        expect(long_ago.reload).not_to be_paid
      end

      it "aren't made again after the manager has undone one" do
        invoice = invoice_that(forgets: false, issued_on: start - 20.days, due_on: start - 1.day)
        run_after(20.days)
        invoice.reload.update!(paid_on: nil, payment_undone_at: Time.current)
        run_after(60.days)
        expect(invoice.reload).not_to be_paid
      end
    end
  end
end
