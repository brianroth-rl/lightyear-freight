require "rails_helper"

RSpec.describe SystemCharge do
  let(:destination) { create(:destination) }

  def problems(**values)
    charge = build(:system_charge, destination:, **values)
    charge.valid?
    charge.errors.full_messages
  end

  it "takes a tariff from 0 to 100 credits a ton, with 2 decimal places", :aggregate_failures do
    [0, 100, "7.25", 12.34, "7.50"].each { |amount| expect(problems(amount:)).to be_empty, amount.to_s }
    ["-1", "100.01", "", "lots", nil].each { |amount| expect(problems(amount:)).to eq(["Amount must be a number from 0 to 100"]), amount.to_s }
    expect(problems(amount: "7.255")).to eq(["Amount can have up to 2 decimal places"])
  end

  it "takes fees in whole credits", :aggregate_failures do
    %i[docking_fee transit_fee].each do |kind|
      [0, 80, "10000"].each { |amount| expect(problems(kind:, amount:)).to be_empty, amount.to_s }
      expect(problems(kind:, amount: "10001")).to eq(["Amount must be a number from 0 to 10,000"])
      expect(problems(kind:, amount: "80.5")).to eq(["Amount has to be in whole credits"])
    end
    expect(problems(kind: "bribe")).to eq(["Charge is not included in the list"])
  end

  it "starts today or later, once a day for each kind", :aggregate_failures do
    expect(problems(starts_on: Date.yesterday)).to eq(["Start date can't be in the past"])
    expect(problems(starts_on: nil)).to eq(["Start date can't be blank"])
    create(:system_charge, destination:)
    expect(problems).to eq(["Start date already has an amount for this charge"])
    expect(problems(kind: :docking_fee)).to be_empty
    expect(build(:system_charge)).to be_valid
  end

  it "can't be changed or deleted once it has started", :aggregate_failures do
    charge = create(:system_charge, destination:, starts_on: Date.tomorrow)
    expect(charge.update(amount: 6)).to be(true)

    travel_to(1.day.from_now) do
      expect(charge.update(amount: 7, starts_on: 1.week.from_now)).to be(false)
      expect(charge.reload.destroy).to be(false)
      expect(charge.reload.amount).to eq(6)
    end
  end

  it "applies until the next one of its kind starts", :aggregate_failures do
    today = Date.current
    create(:system_charge, destination:, amount: 5, starts_on: today + 10)
    create(:system_charge, destination:, kind: :transit_fee, amount: 40, starts_on: today + 15)
    create(:system_charge, destination:, amount: 8, starts_on: today + 20)

    expect(destination.reload.charge_on(:tariff, today + 9)).to be_nil
    expect([10, 19, 20, 99].map { |days| destination.charge_on(:tariff, today + days).amount }).to eq([5, 5, 8, 8])
    expect(described_class.amount_for(destination.name, :transit_fee, on: today + 20)).to eq(40)
    expect(described_class.amount_for(destination.name, :docking_fee, on: today + 20)).to be_nil
  end

  it "writes amounts plainly" do
    expect(["3.00", "7.50", "7.25", "0.50", "1"].map { |rate| described_class.tariff_text(rate) }).to eq(
      ["3 credits per metric ton", "7.5 credits per metric ton", "7.25 credits per metric ton", "0.5 credits per metric ton", "1 credit per metric ton"]
    )
  end
end
