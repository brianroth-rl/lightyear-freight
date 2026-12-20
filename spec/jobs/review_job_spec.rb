require "rails_helper"

RSpec.describe ReviewJob do
  it "runs a queued review" do
    review = create(:review, job: create(:note).job)
    stub_claude
    described_class.perform_now(review.id)

    expect(review.reload).to be_succeeded
  end

  it "won't pay for the same review twice" do
    review = create(:review, status: :succeeded)
    described_class.perform_now(review.id)

    expect(WebMock).not_to have_requested(:post, ClaudeHelpers::CLAUDE_URL)
  end

  it "tells Sidekiq not to retry" do
    expect(described_class.get_sidekiq_options["retry"]).to be(false)
  end
end
