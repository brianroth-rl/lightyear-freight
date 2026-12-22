require "rails_helper"

RSpec.describe "A job's system charges" do
  let(:charges) { { tariff_rate: 3, tariff_amount: 120, docking_fee: 80, transit_fees: [["Scarif", 40], ["Naboo", 25]] } }
  let(:job) { create(:job, :delivered, destination: "Kessel", quoted_price: 1_600, mass_tonnes: 40, **charges) }

  it "go on the invoice after the freight, before other charges, and are in the total", :aggregate_failures do
    create(:job_charge, job:, amount: 50)
    invoice = job.create_delivery_invoice!

    expect(invoice.lines.sort_by(&:id).map { |line| [line.charge_type, line.description, line.amount] }.first(4)).to eq(
      [["freight", "Freight, Vega to Kessel", 1_600], ["tariff", "Tariff, Kessel, 3 credits per metric ton", 120],
       ["system_docking_fee", "Docking fee, Kessel", 80], ["transit_fee", "Transit fees: Scarif 40, Naboo 25", 65]]
    )
    expect(invoice.lines.reject(&:agreed?).map(&:charge_type)).to eq(["bribe"])
    expect(invoice.total).to eq(1_915)
    expect(job.reload.total_price).to eq(1_865)
  end

  it "leave the invoice alone where there are none" do
    job.update!(charges.transform_values { nil })
    expect(job.delivery_lines.map(&:charge_type)).to eq(%w[freight])
  end

  it "round the tariff to the nearest credit, with halves up", :aggregate_failures do
    expect(SystemCharge.tariff_for(1, 0.5)).to eq(1)
    expect(SystemCharge.tariff_for(1, 0.49)).to eq(0)
    expect(SystemCharge.tariff_for(33, 7.25)).to eq(239)
  end

  it "can't be added to an invoice by hand", :aggregate_failures do
    invoice = job.create_delivery_invoice!
    InvoiceLine::AGREED.each do |charge_type|
      line = invoice.lines.build(charge_type:, description: "Again", amount: 5)
      expect(invoice.add_charge(line)).to eq(:invalid)
      expect(line.errors.full_messages).to eq(["Charge type can't be added by hand"])
      invoice.lines.delete(line)
    end
  end

  it "are billed on an uninvoiced delivery" do
    job
    RuleChecks.new.call
    expect(Issue.find_by!(kind: "missing_invoice").amount).to eq(1_865)
  end

  it "are shown to reviews as already billed, and never reported", :aggregate_failures do
    prompt = UnbilledCharges::Prompt.new(create(:job, :in_transit, destination: "Kessel", **charges))

    expect(prompt.job_details).to include('"charge_type": "tariff"', '"charge_type": "system_docking_fee"', '"description": "Transit fees: Scarif 40, Naboo 25"')
    expect(prompt.instructions).to include("so never report one of them", "Report `docking_fee` only for what a dock cost on top of it")
    expect(FeeSchedule::CHARGE_TYPES & %w[tariff system_docking_fee transit_fee]).to be_empty
    expect(%w[docking_fee system_docking_fee bribe].map { |type| FeeSchedule.label(type) }).to eq(["Extra docking fee", "Docking fee", "Bribe"])
  end
end
