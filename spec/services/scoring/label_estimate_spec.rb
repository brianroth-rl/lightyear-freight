require "rails_helper"

RSpec.describe Scoring::LabelEstimate do
  it "uses the best evidence there is", :aggregate_failures do
    haiku = described_class.new("claude-haiku-5-5")
    expect(haiku.describe(100)).to start_with("an unknown amount")

    create(:review, cost_usd: 0.04)
    expect(haiku.describe(100)).to eq("about $0.10, a rough guess from earlier reviews")
    expect(haiku.describe(1)).to start_with("about $0.01")

    create(:label_score_run, model: "claude-opus-5-5", results: [{ "outcome" => "right", "cost_usd" => 0.02 }])
    expect(haiku.describe(100)).to eq("about $0.05, a rough guess from another model's labels")

    create(:job_label, cost_usd: 0.003)
    expect(haiku.describe(100)).to eq("about $0.30, going by earlier labels")
  end
end
