require "rails_helper"

RSpec.describe "Rule runs" do
  it "runs the rules and says what changed", :aggregate_failures do
    create(:job, :delivered)

    expect { post rule_runs_path }.to change(Issue.open, :count).by(1)

    expect(response).to redirect_to(root_path)
    follow_redirect!
    expect(response.body).to include("Rules run: 1 new, 0 resolved.", "Rules last run less than a minute ago")
  end
end
