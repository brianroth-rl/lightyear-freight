require "rails_helper"

RSpec.describe Tariff do
  let(:destination) { create(:destination) }

  def problems(**values)
    tariff = build(:tariff, destination:, **values)
    tariff.valid?
    tariff.errors.full_messages
  end

  it "takes a rate from 0 to 100, with 2 decimal places", :aggregate_failures do
    [0, 100, "7.25", 12.34, "7.50"].each { |rate| expect(problems(rate:)).to be_empty, rate.to_s }
    ["-1", "100.01", "", "lots"].each { |rate| expect(problems(rate:).join).to start_with("Rate "), rate.to_s }
    expect(problems(rate: "7.255")).to eq(["Rate can have up to 2 decimal places"])
  end

  it "starts today or later, once for each day", :aggregate_failures do
    expect(problems(starts_on: Date.yesterday)).to eq(["Start date can't be in the past"])
    expect(problems(starts_on: nil)).to eq(["Start date can't be blank"])
    create(:tariff, destination:)
    expect(problems).to eq(["Start date already has a rate"])
    expect(build(:tariff)).to be_valid
  end

  it "can't be changed or deleted once it has started", :aggregate_failures do
    tariff = create(:tariff, destination:, starts_on: Date.tomorrow)
    expect(tariff.update(rate: 6)).to be(true)

    travel_to(1.day.from_now) do
      expect(tariff.update(rate: 7, starts_on: 1.week.from_now)).to be(false)
      expect(tariff.reload.destroy).to be(false)
      expect(tariff.reload.rate).to eq(6)
    end
  end

  it "applies until the next one starts", :aggregate_failures do
    today = Date.current
    create(:tariff, destination:, rate: 5, starts_on: today + 10)
    create(:tariff, destination:, rate: 8, starts_on: today + 20)

    expect(destination.reload.tariff_on(today + 9)).to be_nil
    expect([10, 19, 20, 99].map { |days| destination.tariff_on(today + days).rate }).to eq([5, 5, 8, 8])
  end
end
