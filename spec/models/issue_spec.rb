require "rails_helper"

RSpec.describe Issue do
  it "needs a reason to be dismissed" do
    issue = build(:issue, status: :dismissed)

    expect(issue).not_to be_valid
    expect(issue.errors).to include(:dismissal_reason)
  end

  it "forgets the reason when it is reopened" do
    issue = create(:issue, status: :dismissed, dismissal_reason: "The goat did it.")
    issue.open!

    expect(issue.reload.dismissal_reason).to be_nil
  end

  it "ranks the largest amounts first, then issues without one, oldest first" do
    newer = create(:issue, arose_at: 1.day.ago)
    older = create(:issue, arose_at: 9.days.ago)
    small = create(:issue, amount: 100)
    large = create(:issue, amount: 5_000)

    expect(described_class.ranked).to eq([large, small, older, newer])
  end
end
