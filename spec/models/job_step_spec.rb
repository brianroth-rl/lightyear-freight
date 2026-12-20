require "rails_helper"

RSpec.describe JobStep do
  let(:job) { create(:job, origin: "Naboo", destination: "Kessel") }

  def take(name, at: Time.current, **note)
    step = described_class.new(job, name, occurred_at: at, note:)
    step.save
    step
  end

  def available = described_class.available_for(job.reload)

  it "takes a job from scheduled to delivered", :aggregate_failures do
    expect(available).to eq(%w[pick_up cancel])
    expect(take("pick_up", at: 5.hours.ago).errors).to be_empty
    expect(job).to have_attributes(status: "in_transit", picked_up_at: 5.hours.ago.change(sec: 0))
    expect(available).to eq(%w[arrive delay])
    2.times { take("delay", at: 4.hours.ago, body: "Ion storm.") }
    take("arrive", at: 3.hours.ago)
    expect(available).to eq(%w[dock deliver])
    take("dock", at: 2.hours.ago)
    expect(available).to eq(%w[deliver])
    take("deliver", at: 1.hour.ago, body: "All signed for.")

    expect(available).to be_empty
    expect(job).to have_attributes(status: "delivered", delivered_at: 1.hour.ago.change(sec: 0))
    expect(job.events.chronological.map(&:description)).to eq(
      ["Loaded at Naboo", "Running behind schedule", "Running behind schedule", "Arrived at Kessel", "Docked at Kessel", "Delivered and signed for"]
    )
    expect(job.notes.pluck(:body, :author_name)).to eq([["Ion storm.", job.pilot.name]] * 2 + [["All signed for.", job.pilot.name]])
  end

  it "lets docking be skipped, and cancels only with a reason", :aggregate_failures do
    expect(take("cancel").errors.full_messages).to eq(["Note: Body can't be blank"])
    expect(available).to eq(%w[pick_up cancel])
    take("cancel", body: "Customer changed their mind.")
    expect(job.reload).to be_cancelled
    expect(job.notes.sole).to have_attributes(source: "dispatcher", author_name: "Dispatch desk")
    expect(job.events.sole).to be_cancelled
    expect(available).to be_empty
  end

  it "refuses times that make no sense, and changes nothing", :aggregate_failures do
    expect(take("pick_up", at: 1.hour.from_now).errors[:occurred_at]).to eq(["can't be in the future"])
    expect(take("pick_up", at: "").errors[:occurred_at]).to eq(["can't be blank"])
    expect(take("pick_up", at: "2026-99-99T10:00").errors[:occurred_at]).to eq(["can't be blank"])
    expect(job.reload).to be_scheduled

    take("pick_up", at: 2.hours.ago)
    expect(take("arrive", at: 3.hours.ago).errors[:occurred_at]).to contain_exactly(start_with("can't be before the last thing"))
    expect(job.events.count).to eq(1)
  end

  it "won't take the same step twice from two open pages", :aggregate_failures do
    first, second = Array.new(2) { described_class.new(Job.find(job.id), "pick_up") }

    expect(first.save).to be(true)
    expect(second.save).to be(false)
    expect(second.errors.full_messages).to contain_exactly(start_with("This job has moved on"))
    expect(job.events.count).to eq(1)
  end
end
