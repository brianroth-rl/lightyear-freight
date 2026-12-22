require "rails_helper"

RSpec.describe "Automatic reviews" do
  let(:setting) { AutoReviewSetting.current }

  def page = Nokogiri::HTML(response.body)

  def save(**fields)
    patch automatic_reviews_path, params: { auto_review_setting: fields }
  end

  def message(job)
    get job_path(job, tab: "reviews")
    page.at_css("#auto-review")&.text
  end

  it "is off until switched on, and says so everywhere", :aggregate_failures do
    get root_path
    expect(page.text.squish).to include("Automatic reviews by Claude are off.")
    get automatic_reviews_path
    expect(page.at_css("input[type=checkbox]")["checked"]).to be_nil
    expect(response.body).to include("No automatic reviews yet.", "$0.00 used today")

    save(enabled: "1", daily_limit_usd: "0.5")
    follow_redirect!
    expect(response.body).to include("Saved. Automatic reviews are on.")
    expect(setting).to have_attributes(enabled: true, daily_limit_usd: 0.5)
    get job_path(create(:job), tab: "reviews")
    expect(page.text.squish).to include("Automatic reviews are on.")
  end

  it "refuses a limit that makes no sense", :aggregate_failures do
    ["0", "", "-1", "500"].each do |daily_limit_usd|
      save(enabled: "1", daily_limit_usd:)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Daily limit must be from $0.02 to $20")
      expect(page.at_css("h1 + .badge").text).to eq("Off")
    end
    expect(setting.reload).not_to be_enabled
  end

  it "plans a review when a job is delivered, and says when", :aggregate_failures do
    deliver = lambda do
      job = create(:job, :in_transit)
      create(:job_event, job:, occurred_at: 2.hours.ago)
      post job_steps_path(job), params: { name: "deliver", step: { occurred_at: 1.hour.ago.to_s }, note: { source: "pilot", author_name: "Rey", body: "" } }
      expect(job.reload).to be_delivered
      job
    end
    expect { expect(message(deliver.call)).to be_nil }.not_to have_enqueued_job(AutoReviewJob)

    setting.update!(enabled: true)
    job = nil
    expect { job = deliver.call }.to have_enqueued_job(AutoReviewJob).once
    expect(message(job)).to include("Claude will review this by itself at")
  end

  it "says what became of each one", :aggregate_failures do
    job = create(:job, :delivered)
    review = create(:review, job:, status: :succeeded, findings: [], cost_usd: 0.0081)
    auto_review = create(:auto_review, job:, status: :started, review:)
    expect(message(job)).to be_nil
    expect(page.text.squish).to include("Nothing found (automatic)")
    get automatic_reviews_path
    expect(page.at_css("tbody tr").text.squish).to include(job.reference, "Nothing found", "$0.0081")
    expect(page.at_css("tbody a[href='#{review_path(review)}']")).to be_present

    auto_review.update!(review: nil, status: :waiting, due_at: 11.minutes.ago)
    { waiting: "late", no_notes: "no notes", switched_off: "switched off", over_limit: "daily limit" }.each do |status, words|
      auto_review.update!(status:)
      expect(message(job)).to include(words)
      get automatic_reviews_path
      expect(page.at_css("tbody tr").text.downcase).to include(words)
    end
  end
end
