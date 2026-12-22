require "rails_helper"
require Rails.root.join("db/seeds/generator")
require Rails.root.join("db/seeds/system_charges")

RSpec.describe Seeds::SystemCharges do
  it "adds the suggested charges once, and keeps any a system already has", :aggregate_failures do
    Seeds::Generator.destinations.each { |entry| Destination.create!(entry) }
    naboo = Destination.find_by!(name: "Naboo")
    create(:system_charge, destination: naboo, kind: :docking_fee, amount: 5, starts_on: Date.tomorrow)

    expect(described_class.add).to eq(SystemCharge.count - 1)
    expect(naboo.system_charges.order(:kind).pluck(:kind, :amount)).to eq([["tariff", 3], ["docking_fee", 5], ["transit_fee", 25]])
    expect(Destination.find_by!(name: "Dagobah").system_charges).to be_empty
    expect(described_class.add).to eq(0)
  end
end
