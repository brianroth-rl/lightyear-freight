require "rails_helper"

RSpec.describe Scoring::LabelMarker do
  let(:truth) { { "event" => "waiting", "cause" => "station", "quantity" => 1.75 } }
  let(:right) { { "what" => "waiting", "cause" => "station", "quantity" => 1.75 } }
  let(:storage) { { "what" => "storage", "cause" => "customer", "quantity" => 4.0 } }

  def outcome(truth, *events)
    described_class.new(truth).mark(events)["outcome"]
  end

  it "marks a job where something happened", :aggregate_failures do
    expect(outcome(truth, right)).to eq("right")
    expect(outcome(truth)).to eq("missed")
    expect(outcome(truth, storage)).to eq("missed")
    expect(outcome(truth, right, storage)).to eq("invented")
    expect(outcome(truth, right.merge("cause" => "customer"))).to eq("wrong_cause")
    expect(outcome(truth, right.merge("quantity" => 2.0))).to eq("wrong_quantity")
    expect(outcome(truth, right.merge("quantity" => nil))).to eq("wrong_quantity")
  end

  it "marks a job where nothing happened", :aggregate_failures do
    expect(outcome(nil)).to eq("right")
    expect(outcome(nil, right)).to eq("invented")
  end

  it "doesn't expect a quantity for a redelivery" do
    expect(outcome({ "event" => "redelivery", "cause" => "customer", "quantity" => 1 }, { "what" => "redelivery", "cause" => "customer" }))
      .to eq("right")
  end

  it "accepts unclear where the cause is debatable, but not the wrong party", :aggregate_failures do
    debatable = truth.merge("cause_debatable" => true)

    expect(outcome(debatable, right.merge("cause" => "unclear"))).to eq("right")
    expect(outcome(debatable, right.merge("cause" => "us"))).to eq("wrong_cause")
    expect(outcome(truth, right.merge("cause" => "unclear"))).to eq("wrong_cause")
  end

  it "doesn't expect a quantity that the note never gave" do
    expect(outcome(truth.except("quantity"), right.merge("quantity" => nil))).to eq("right")
  end
end
