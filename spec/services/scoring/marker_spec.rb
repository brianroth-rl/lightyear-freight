require "rails_helper"

RSpec.describe Scoring::Marker do
  def found(charge_type, amount)
    UnbilledCharges::AnswerCheck::Checked.new(
      note_id: 1, quote: "Nine hours.", charge_type:, quantity: 1, explanation: "Because.", amount:, calculation: "", problem: nil
    )
  end

  context "when there is a charge to find" do
    let(:marker) do
      described_class.new("reference" => "LF-1", "expected" => [{ "charge_type" => "docking_wait", "quantity" => 9, "amount" => 1_050 }])
    end

    it "marks the right type and amount as caught" do
      expect(marker.mark([found("docking_wait", 1_050)])).to include("outcome" => "caught", "extra" => [])
    end

    it "marks the right type with another amount as a wrong amount" do
      expect(marker.mark([found("docking_wait", 900)])).to include("outcome" => "wrong_amount", "extra" => [])
    end

    it "marks an empty answer as missed" do
      expect(marker.mark([])).to include("outcome" => "missed", "extra" => [])
    end

    it "marks another charge type as missed, and as wrongly flagged", :aggregate_failures do
      marked = marker.mark([found("storage", 1_050)])

      expect(marked["outcome"]).to eq("missed")
      expect(marked["extra"].sole).to include("charge_type" => "storage")
    end

    it "still reports an extra charge when the right one was caught", :aggregate_failures do
      marked = marker.mark([found("docking_wait", 1_050), found("redelivery", 400)])

      expect(marked["outcome"]).to eq("caught")
      expect(marked["extra"].sole).to include("charge_type" => "redelivery")
    end
  end

  context "when it is a trap" do
    let(:marker) { described_class.new("reference" => "LF-1", "trap" => "own_fault", "expected" => []) }

    it "is avoided by finding nothing, and fools Claude otherwise", :aggregate_failures do
      expect(marker.mark([])).to include("outcome" => "avoided")
      expect(marker.mark([found("storage", 75)])).to include("outcome" => "fooled")
      expect(marker.group).to eq("own_fault")
    end
  end
end
