require "rails_helper"

RSpec.describe "Reviews" do
  let(:job) { create(:note, body: "Nine hours waiting.").job }

  describe "POST /jobs/:reference/reviews" do
    it "queues a review and shows its page", :aggregate_failures do
      expect { post job_reviews_path(job) }.to have_enqueued_job(ReviewJob).once

      review = job.reviews.sole
      expect(review).to have_attributes(status: "queued", model: "claude-opus-5-5")
      expect(response).to redirect_to(review_path(review))
    end

    it "ignores a second click while the first is waiting", :aggregate_failures do
      expect { 2.times { post job_reviews_path(job) } }.to have_enqueued_job(ReviewJob).once
      expect(job.reviews.count).to eq(1)
    end

    it "starts again if the last review got stuck" do
      create(:review, job:, status: :running, updated_at: 6.minutes.ago)

      expect { post job_reviews_path(job) }.to have_enqueued_job(ReviewJob).once
    end

    it "won't review a job that has no notes", :aggregate_failures do
      empty = create(:job)

      expect { post job_reviews_path(empty) }.not_to have_enqueued_job
      expect(response).to redirect_to(job_path(empty, tab: "reviews", anchor: "details"))
    end
  end

  describe "GET /reviews/:id" do
    def show(review)
      get review_path(review)
      response.body
    end

    it "refreshes itself only while Claude is working", :aggregate_failures do
      expect(show(create(:review, job:))).to include('http-equiv="refresh"', "Claude is reading the notes")
      expect(show(create(:review, job:, status: :failed, error: "No luck."))).not_to include('http-equiv="refresh"')
    end

    it "shows what went wrong and offers another go" do
      expect(show(create(:review, job:, status: :failed, error: "Couldn't reach Claude."))).to include("reach Claude.", "Try again")
    end

    it "stops waiting for a review that got stuck", :aggregate_failures do
      body = show(create(:review, job:, status: :running, updated_at: 6.minutes.ago))

      expect(body).to include("Is the Sidekiq worker running?", "Try again")
      expect(body).not_to include('http-equiv="refresh"')
    end

    it "shows accepted and rejected findings, and the whole exchange", :aggregate_failures do
      note = job.notes.sole
      stub_claude(finding(note), finding(note, charge_type: "storage", quote: "Made this up.", quantity: 5))
      review = create(:review, job:)
      UnbilledCharges::RunReview.new(review).call
      body = show(review)

      expect(body).to include("Found 1 omitted charge", money("1,050"), "The quote isn&#39;t in the note.")
      expect(body).to include("$0.0140", "Nine hours is a long time.", "msg_test", "You check finished work")
      expect(body).to include(issue_path(job.issues.sole))
    end

    it "says when nothing was found" do
      expect(show(create(:review, job:, status: :succeeded, findings: []))).to include("Nothing found")
    end
  end

  it "puts what Claude found on the home page, with the panel on the issue", :aggregate_failures do
    stub_claude(finding(job.notes.sole))
    UnbilledCharges::RunReview.new(create(:review, job:)).call

    get root_path
    expect(response.body).to include("Omitted charge", money("1,050"))

    get issue_path(job.issues.sole)
    expect(response.body).to include("Behind the scenes", "9 hours, less 2 free", "The station kept us waiting.")
  end
end
