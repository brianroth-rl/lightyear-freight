require "rails_helper"

RSpec.describe AutoReview do
  include ActiveJob::TestHelper

  let(:setting) { AutoReviewSetting.current }
  let(:job) { create(:note, job: create(:job, :delivered), body: "Nine hours waiting.").job }
  let(:auto_review) { create(:auto_review, job:) }

  before { setting.update!(enabled: true) }

  def run = AutoReviewJob.perform_now(auto_review.id)

  # An automatic review that has already happened.
  def spend(cost, **)
    create(:auto_review, status: :started, review: create(:review, status: :succeeded, cost_usd: cost, **))
  end

  it "starts switched off, with a limit" do
    AutoReviewSetting.delete_all
    expect(AutoReviewSetting.current).to have_attributes(enabled: false, daily_limit_usd: 0.25)
  end

  it "waits an hour, and only if switched on", :aggregate_failures do
    freeze_time do
      expect { described_class.schedule(job) }.to have_enqueued_job(AutoReviewJob).at(1.hour.from_now)
      expect(job.auto_review).to be_waiting
    end
    setting.update!(enabled: false)
    expect { described_class.schedule(create(:job, :delivered)) }.not_to have_enqueued_job
    expect(described_class.count).to eq(1)
  end

  it "reviews the job once, and records the issue", :aggregate_failures do
    request = stub_claude(finding(job.notes.sole))
    perform_enqueued_jobs { 2.times { run } }

    expect(request).to have_been_requested.once
    expect(auto_review.reload).to be_started
    expect(auto_review.review).to be_succeeded
    expect(job.issues.unbilled_charge.sole).to be_open
  end

  it "skips when there is a reason to, and never calls Claude", :aggregate_failures do
    setting.update!(enabled: false)
    expect { run }.not_to have_enqueued_job
    expect(auto_review.reload).to be_switched_off

    setting.update!(enabled: true)
    auto_review.waiting!
    review = create(:review, job:, status: :succeeded)
    expect { run }.not_to have_enqueued_job
    expect(auto_review.reload).to be_already_reviewed

    auto_review.waiting!
    review.update!(status: :failed)
    job.notes.sole.update!(source: :system_note)
    expect { run }.not_to have_enqueued_job
    expect(auto_review.reload).to be_no_notes
  end

  it "ignores a review from before the delivery" do
    create(:review, job:, status: :succeeded, created_at: 1.day.ago)
    expect { run }.to have_enqueued_job(ReviewJob)
  end

  it "stops at the daily limit, and starts again the next day", :aggregate_failures do
    setting.update!(daily_limit_usd: 0.05)
    spend(0.02)
    spend(0.02, created_at: 1.day.ago)
    create(:review, status: :succeeded, cost_usd: 5)
    expect(setting.spent_today).to eq(0.02)
    expect(setting).to be_room_for_another

    spend(nil)
    expect(setting.spent_today).to eq(0.04)
    expect { run }.not_to have_enqueued_job
    expect(auto_review.reload).to be_over_limit

    auto_review.waiting!
    travel_to(1.day.from_now) { expect { run }.to have_enqueued_job(ReviewJob) }
  end

  it "ignores a job left over from before a database reset", :aggregate_failures do
    auto_review.update!(due_at: 30.minutes.from_now)
    expect { run }.not_to have_enqueued_job
    expect(auto_review.reload).to be_waiting
    expect { AutoReviewJob.perform_now(0) }.not_to raise_error
  end

  it "goes when its job does" do
    auto_review.update!(review: create(:review, job:))
    expect { job.destroy! }.to change(described_class, :count).by(-1)
  end
end
