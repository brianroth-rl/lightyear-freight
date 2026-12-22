require "rails_helper"

RSpec.describe AtRiskJobs do
  let(:now) { Time.zone.local(2026, 12, 10, 12) }

  before { travel_to(now) }

  def flying(**) = create(:job, :in_transit, picked_up_at: now - 4.days, **)

  def reasons = described_class.new.call.transform_keys(&:reference)

  it "warns when a scheduled job has less than 3 days left", :aggregate_failures do
    create(:job, reference: "LF-1", promised_at: now + 3.days)
    create(:job, reference: "LF-2", promised_at: now + 3.days - 1.second)
    create(:job, reference: "LF-3", promised_at: now - 1.second)
    create(:job, reference: "LF-4", promised_at: now + 1.day, status: :cancelled)

    expect(reasons).to eq("LF-2" => "Promised for 13 Dec 2026, 11:59, less than 3 days away, and not picked up yet.")
  end

  it "says when the pilot is still flying something else" do
    pilot = create(:pilot, name: "Kare Kun")
    %w[LF-1 LF-2].each { |reference| flying(pilot:, reference:, promised_at: now + 9.days) }
    create(:job, pilot:, reference: "LF-3", promised_at: now + 1.day)

    expect(reasons.fetch("LF-3")).to end_with("not picked up yet. Kare Kun is still flying LF-1 and LF-2.")
  end

  it "warns when a job in transit hasn't been delivered with less than 12 hours left", :aggregate_failures do
    flying(reference: "LF-1", promised_at: now + 12.hours)
    late_soon = flying(reference: "LF-2", promised_at: now + 11.hours)
    expect(reasons).to eq("LF-2" => "Promised for 10 Dec 2026, 23:00, less than 12 hours away, and hasn't been delivered.")

    late_soon.update!(status: :delivered, delivered_at: now - 1.hour)
    expect(reasons).to be_empty
  end

  it "keeps warning about a job that was picked up too late", :aggregate_failures do
    create(:job, :in_transit, reference: "LF-1", picked_up_at: now - 1.hour, promised_at: now + 71.hours)
    create(:job, :in_transit, reference: "LF-2", picked_up_at: now - 1.hour, promised_at: now + 70.hours)
    expect(reasons).to eq("LF-2" => "Promised for 13 Dec 2026, 10:00, but picked up less than 3 days before that, and hasn't been delivered.")
  end

  it "uses a job's own travel time if it has one", :aggregate_failures do
    create(:job, reference: "LF-1", travel_hours: 60, promised_at: now + 60.hours)
    create(:job, reference: "LF-2", travel_hours: 152, promised_at: now + 151.hours)
    create(:job, :in_transit, reference: "LF-3", travel_hours: 60, picked_up_at: now - 1.hour, promised_at: now + 59.hours)
    create(:job, :in_transit, reference: "LF-4", travel_hours: 60, picked_up_at: now - 1.hour, promised_at: now + 58.hours)
    expect(reasons).to eq(
      "LF-2" => "Promised for 16 Dec 2026, 19:00, but the trip takes about 6.3 days, and it hasn't been picked up yet.",
      "LF-4" => "Promised for 12 Dec 2026, 22:00, but picked up too late for a trip of about 2.5 days, and hasn't been delivered."
    )
  end

  it "becomes a late delivery if nothing changes", :aggregate_failures do
    job = create(:job, promised_at: now + 1.day)
    RuleChecks.new.call
    expect(job.issues.open.pluck(:kind)).to eq(["at_risk"])

    travel_to(now + 2.days)
    RuleChecks.new.call
    expect(job.issues.open.pluck(:kind)).to eq(["late_job"])
    expect(job.issues.at_risk.sole).to be_resolved
  end
end
