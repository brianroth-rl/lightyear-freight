require "rails_helper"
require Rails.root.join("db/seeds/generator")

RSpec.describe FeeSchedule do
  def amount(charge_type, quantity)
    described_class.price(charge_type, quantity).amount
  end

  it "gives the first 2 hours of docking free, then charges for each started hour", :aggregate_failures do
    expect(amount("docking_wait", 1.5)).to eq(0)
    expect(amount("docking_wait", 2)).to eq(0)
    expect(amount("docking_wait", 2.1)).to eq(150)
    expect(amount("docking_wait", 3)).to eq(150)
    expect(amount("docking_wait", 4.5)).to eq(450)
    expect(amount("docking_wait", 9)).to eq(1_050)
  end

  it "gives the first day of storage free, then charges for each day", :aggregate_failures do
    expect(amount("storage", 1)).to eq(0)
    expect(amount("storage", 2)).to eq(75)
    expect(amount("storage", 6)).to eq(375)
  end

  it "charges a flat fee for the others, whatever the quantity", :aggregate_failures do
    expect(amount("redelivery", 3)).to eq(400)
    expect(amount("special_handling", 1)).to eq(250)
  end

  it "bills what we paid for bribes and fees", :aggregate_failures do
    described_class::AT_COST.each { |type| expect(amount(type, 320.0)).to eq(320) }
  end

  it "explains its arithmetic" do
    expect(described_class.price("docking_wait", 4.5).calculation).to eq("4.5 hours, less 2 free, is 3 × 150 cr")
  end

  it "has a rule for every charge type" do
    expect(described_class.rules.keys).to eq(described_class::CHARGE_TYPES)
  end

  it "agrees with every amount in the answer key", :aggregate_failures do
    expected = Seeds::Generator.scenarios.flat_map { |scenario| scenario["expected"] }

    expect(expected.size).to eq(20)
    expected.each { |charge| expect(amount(charge["charge_type"], charge["quantity"])).to eq(charge["amount"]) }
  end
end
