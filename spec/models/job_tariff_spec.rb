require "rails_helper"

RSpec.describe "A job's tariff" do
  let(:job) { create(:job, :delivered, destination: "Kessel", quoted_price: 1_600, mass_tonnes: 40, tariff_rate: 3, tariff_amount: 120) }

  it "goes on the invoice after the freight, before other charges, and is in the total", :aggregate_failures do
    create(:job_charge, job:, amount: 50)
    invoice = job.create_delivery_invoice!
    lines = invoice.lines.sort_by(&:id)

    expect(lines.first(2).map { |line| [line.charge_type, line.description, line.amount] }).to eq(
      [["freight", "Freight, Vega to Kessel", 1_600], ["tariff", "Tariff, Kessel, 3 credits per metric ton", 120]]
    )
    expect(lines.map(&:charge_type)).to eq(%w[freight tariff bribe])
    expect(invoice.total).to eq(1_770)
  end

  it "leaves the invoice alone where there is none" do
    job.update!(tariff_rate: nil, tariff_amount: nil)
    expect(job.delivery_lines.map(&:charge_type)).to eq(%w[freight])
  end

  it "rounds to the nearest credit, with halves up", :aggregate_failures do
    expect(SystemCharge.tariff_for(1, 0.5)).to eq(1)
    expect(SystemCharge.tariff_for(1, 0.49)).to eq(0)
    expect(SystemCharge.tariff_for(33, 7.25)).to eq(239)
  end

  it "can't be added to an invoice by hand", :aggregate_failures do
    invoice = job.create_delivery_invoice!
    %w[tariff freight].each do |charge_type|
      line = invoice.lines.build(charge_type:, description: "Again", amount: 5)
      expect(invoice.add_charge(line)).to eq(:invalid)
      expect(line.errors.full_messages).to eq(["Charge type can't be added by hand"])
      invoice.lines.delete(line)
    end
  end

  it "is billed on an uninvoiced delivery" do
    job
    RuleChecks.new.call
    expect(Issue.find_by!(kind: "missing_invoice").amount).to eq(1_720)
  end

  it "is shown to reviews as already billed, and never reported", :aggregate_failures do
    in_progress = create(:job, :in_transit, destination: "Kessel", tariff_rate: 7.5, tariff_amount: 120)
    prompt = UnbilledCharges::Prompt.new(in_progress)

    expect(prompt.job_details).to include('"charge_type": "tariff"', '"description": "Tariff, Kessel, 7.5 credits per metric ton"')
    expect(prompt.instructions).to include("never report a tariff")
    expect(FeeSchedule::CHARGE_TYPES).not_to include("tariff")
  end
end
