require "rails_helper"

RSpec.describe PilotPlan do
  # 370 pixels is 25,000 light-years, which is a day's empty flight. Naboo, Kessel and Endor are in a line, a day apart.
  before do
    travel_to(now)
    places = { "Naboo" => 0, "Kessel" => 370, "Endor" => 740 }.map { |name, map_x| create(:destination, name:, map_x:, map_y: 0) }
    places.each_cons(2) { |from, to| Lane.create!(from:, to:) }
  end

  let(:now) { Time.utc(2026, 12, 10, 12) }
  let(:pilot) { create(:pilot, name: "Ric Olie") }

  def plan = described_class.new(pilot)

  def job(name, from, to, **)
    create(:job, pilot:, reference: name, origin: from, destination: to, travel_hours: 72, promised_at: now + 30.days, **)
  end

  it "knows where a pilot is", :aggregate_failures do
    expect(plan).to have_attributes(place: nil, there_at: nil, stops: [])

    job("LF-1", "Naboo", "Endor", status: :delivered, picked_up_at: now - 5.days, delivered_at: now - 2.days)
    expect(plan).to have_attributes(place: "Endor", there_at: now - 2.days)

    flying = job("LF-2", "Endor", "Kessel", status: :in_transit, picked_up_at: now - 1.day)
    expect(plan).to have_attributes(place: "Kessel", there_at: now + 2.days, carrying: flying)
  end

  it "adds the empty flight before each job", :aggregate_failures do
    job("LF-1", "Naboo", "Endor", status: :delivered, picked_up_at: now - 3.days, delivered_at: now)
    job("LF-2", "Naboo", "Kessel", planned_pickup_at: now + 1.day)
    job("LF-3", "Kessel", "Naboo", planned_pickup_at: now + 9.days)
    first, second = plan.stops
    expect(first).to have_attributes(from: "Endor", empty: 50_000, pickup_at: now + 2.days, done_at: now + 5.days)
    expect(second).to have_attributes(from: "Kessel", empty: 0, pickup_at: now + 9.days)
  end

  it "uses the first gap that is long enough, and never makes another job late", :aggregate_failures do
    job("LF-1", "Endor", "Naboo", status: :delivered, picked_up_at: now - 3.days, delivered_at: now)
    waiting = job("LF-2", "Kessel", "Endor", planned_pickup_at: now + 1.day, promised_at: now + 8.days)
    # Before LF-2: there on day 3, then LF-2 is done on day 7.
    spot = plan.place_job("Naboo", "Kessel", 72)
    expect(spot).to have_attributes(from: "Naboo", pickup_at: now, done_at: now + 3.days)
    spot.save_following
    expect(waiting.reload.planned_pickup_at).to eq(now + 3.days)

    # There is no longer time before it, so it goes after.
    waiting.update!(promised_at: now + 5.days, planned_pickup_at: now + 1.day)
    expect(plan.place_job("Naboo", "Kessel", 72)).to have_attributes(from: "Endor", pickup_at: now + 6.days, following: [])
  end

  it "refuses a booking its pilot can't make, and takes one they can", :aggregate_failures do
    job("LF-1", "Naboo", "Endor", status: :in_transit, picked_up_at: now)
    booking = create(:booking, pilot:, origin: "Naboo", destination: "Kessel", quoted_price: 900, promised_at: now + 7.days)
    expect(booking.promised_too_soon?).to be(true)
    expect(booking.book).to eq(:invalid)
    expect(booking.errors[:promised_at].sole).to include("Ric Olie can't pick it up before 15 Dec 2026, 12:00")
    expect(BookingChat::Prompt.facts(booking)[:trip]).to include(pilot_comes_from: "Endor", pilot_flies_empty_light_years: 50_000, promised_too_soon: true)

    booking.update!(promised_at: booking.earliest_delivery)
    expect(booking.book).to eq(:booked)
    expect(booking.job.planned_pickup_at).to eq(now + 5.days)
  end

  it "offers another pilot only if they can make it, unless the job is late anyway", :aggregate_failures do
    late = create(:job, pilot: create(:pilot), origin: "Naboo", destination: "Kessel", travel_hours: 72, promised_at: now + 5.days)
    job("LF-1", "Naboo", "Endor", status: :delivered, picked_up_at: now - 3.days, delivered_at: now)
    expect(late.change_pilot(pilot)).to eq(:changed)
    expect(late.reload.planned_pickup_at).to eq(now + 2.days)

    other = create(:pilot)
    create(:job, pilot: other, origin: "Naboo", destination: "Endor", status: :in_transit, picked_up_at: now, travel_hours: 72)
    expect(Job.find(late.id).change_pilot(other)).to eq(:too_late)
    late.update!(promised_at: now + 1.day)
    expect(Job.find(late.id).change_pilot(other)).to eq(:too_late)
    expect(Job.find(late.id).change_pilot(create(:pilot))).to eq(:changed)
  end

  it "won't record a pickup before the pilot could get there", :aggregate_failures do
    job("LF-1", "Naboo", "Endor", status: :delivered, picked_up_at: now - 4.days, delivered_at: now - 1.day)
    waiting = job("LF-2", "Naboo", "Kessel")
    step = JobStep.new(waiting, "pick_up", occurred_at: now.to_s, note: {})
    expect(step.save).to be(false)
    expect(step.errors[:occurred_at].sole).to include("could get to Naboo", "11 Dec 2026, 12:00")
    waiting.update!(pilot_assigned_at: now)
    expect(described_class.reaches(waiting)).to eq(now + 2.days)
    expect(plan.stops.sole.pickup_at).to eq(now + 2.days)
    travel_to(now + 2.days)
    expect(JobStep.new(waiting, "pick_up", occurred_at: Time.current.to_s, note: {}).save).to be(true)
  end

  it "warns early when the pilot is too far away" do
    job("LF-1", "Naboo", "Endor", status: :delivered, picked_up_at: now - 4.days, delivered_at: now)
    job("LF-2", "Naboo", "Kessel", promised_at: now + 4.days)
    expect(AtRiskJobs.new.call.values.sole).to eq(
      "Promised for 14 Dec 2026, 12:00, but Ric Olie isn't due to pick it up until 12 Dec 2026, 12:00 or deliver it until 15 Dec 2026, 12:00."
    )
  end
end
