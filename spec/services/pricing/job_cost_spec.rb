require "rails_helper"

RSpec.describe Pricing::JobCost do
  let(:delivered_at) { Time.utc(2026, 11, 1, 12) }

  # Arrived this many hours before delivery. lines are extra charges that were billed.
  def job(hours:, lines: {}, due_on: Date.current, paid_on: Date.current)
    job = create(:job, :delivered, picked_up_at: delivered_at - 30.days, promised_at: delivered_at, delivered_at:)
    create(:job_event, job:, kind: :arrived, occurred_at: delivered_at - hours.hours)
    invoice = create(:invoice, job:, issued_on: due_on - 14, due_on:, paid_on:)
    { freight: 2_000, **lines }.each { |charge_type, amount| create(:invoice_line, invoice:, charge_type:, amount:) }
    job.reload
  end

  def cost(job, *events)
    described_class.new(job, events.map(&:stringify_keys))
  end

  def event(what, cause = "customer", quantity = nil)
    { what:, cause:, quantity: }
  end

  it "counts waiting after an hour of unloading, less what was billed", :aggregate_failures do
    expect(cost(job(hours: 1)).waiting).to eq(0)
    expect(cost(job(hours: 0.5)).waiting).to eq(0)
    expect(cost(job(hours: 6)).waiting).to eq(500)
    expect(cost(job(hours: 6, lines: { docking_wait: 450 })).waiting).to eq(50)
    expect(cost(job(hours: 2, lines: { docking_wait: 450 })).waiting).to eq(0)
  end

  it "charges the fee for extra work, less what was billed", :aggregate_failures do
    expect(cost(job(hours: 1), event("special_handling")).extra_work).to eq(250)
    expect(cost(job(hours: 1, lines: { special_handling: 250 }), event("special_handling")).extra_work).to eq(0)
    expect(cost(job(hours: 1), event("special_handling"), event("redelivery")).extra_work).to eq(650)
    expect(cost(job(hours: 121), event("storage", "customer", 5)).extra_work).to eq(300)
  end

  it "uses the timeline when the notes don't say how many days" do
    expect(cost(job(hours: 121), event("storage")).extra_work).to eq(300)
  end

  it "never counts the same time twice", :aggregate_failures do
    expect(cost(job(hours: 20), event("redelivery"))).to have_attributes(waiting: 0, extra_work: 400)
    expect(cost(job(hours: 121), event("storage", "customer", 5))).to have_attributes(waiting: 0, extra_work: 300)
    expect(cost(job(hours: 4), event("special_handling"))).to have_attributes(waiting: 300, extra_work: 250)
  end

  it "leaves out problems we caused", :aggregate_failures do
    expect(cost(job(hours: 8), event("waiting", "us")).total).to eq(0)
    expect(cost(job(hours: 20), event("redelivery", "us")).total).to eq(0)
    expect(cost(job(hours: 1), event("special_handling", "us")).total).to eq(0)
  end

  it "says who caused it, and admits when nobody knows", :aggregate_failures do
    expect(cost(job(hours: 6), event("waiting", "station")).by_cause).to include("station" => 500)
    expect(cost(job(hours: 6), event("waiting", "unclear")).by_cause).to include("unknown" => 500)
    expect(cost(job(hours: 6)).by_cause).to include("unknown" => 500)
    expect(cost(job(hours: 6), event("waiting", "station"), event("special_handling")).by_cause).to include("station" => 500, "customer" => 250)
  end

  it "charges 1% a month for late payment, up to today if unpaid", :aggregate_failures do
    expect(cost(job(hours: 1, due_on: 60.days.ago.to_date, paid_on: 30.days.ago.to_date)).late_payment).to eq(20)
    expect(cost(job(hours: 1, due_on: 60.days.ago.to_date, paid_on: nil)).late_payment).to eq(40)
    expect(cost(job(hours: 1, due_on: 10.days.ago.to_date, paid_on: 20.days.ago.to_date)).late_payment).to eq(0)
  end

  it "works out what would be left if we had billed everything", :aggregate_failures do
    # 6 hours is 4 billable hours at 150, which more than covers the 500 it cost.
    expect(cost(job(hours: 6), event("waiting", "station", 6)).total_if_billed).to eq(0)
    # 2 hours are free, so nothing could have been billed.
    expect(cost(job(hours: 3), event("waiting", "station", 2)).total_if_billed).to eq(200)
    # Nobody wrote it down, so it couldn't have been billed.
    expect(cost(job(hours: 6)).total_if_billed).to eq(500)
    expect(cost(job(hours: 1), event("redelivery")).total_if_billed).to eq(0)
    expect(cost(job(hours: 1, due_on: 60.days.ago.to_date, paid_on: nil), event("redelivery")).total_if_billed).to eq(40)
  end

  it "copes with a job that has no invoice or arrival" do
    expect(cost(create(:job, :delivered, quoted_price: 900))).to have_attributes(total: 0, revenue: 900)
  end
end
