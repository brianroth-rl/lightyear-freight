require "rails_helper"

RSpec.describe Scoring::Report do
  def result(reference, group, outcome, **changes)
    { "reference" => reference, "group" => group, "outcome" => outcome, "expected" => [], "found" => [], "extra" => [],
      "rejected" => 0, "cost_usd" => 0.01 }.merge(changes.stringify_keys)
  end

  let(:charge) { { "charge_type" => "docking_wait", "amount" => 1_050, "explanation" => "The dock was shut." } }
  let(:run) do
    create(:score_run, planned_count: 5, results: [
             result("LF-1", "docking_wait", "caught", expected: [charge], found: [charge]),
             result("LF-2", "docking_wait", "missed", expected: [charge], rejected: 1),
             result("LF-3", "own_fault", "fooled", found: [charge], extra: [charge]),
             result("LF-4", "own_fault", "failed", error: "Too busy.", cost_usd: nil)
           ])
  end

  it "adds up the score and explains each mistake", :aggregate_failures do
    text = described_class.new(run).to_s

    expect(text).to include("Caught           1 of 2", "Missed           1", "Wrongly flagged  1 (fooled by 1 of 1 traps)", "$0.03")
    expect(text).to include("Failed calls     1", "Not finished     4 of 5 jobs")
    expect(text).to include("LF-2 (docking wait): missed", "Expected: docking wait, 1050 cr", "1 rejected by Ruby's checks")
    expect(text).to include("LF-3 (own fault): fooled", "Claude:   The dock was shut.", "Error:    Too busy.")
    expect(text).not_to include("LF-1 ")
  end

  it "lists runs side by side" do
    expect(described_class.history([run])).to match(%r{claude-opus-5-5 .*abcd1234 .*1/2.*\$0\.03.*incomplete})
  end
end
