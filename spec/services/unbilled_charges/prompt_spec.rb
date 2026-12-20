require "rails_helper"

RSpec.describe UnbilledCharges::Prompt do
  subject(:prompt) { described_class.new(job) }

  let(:job) { create(:job, :delivered, cargo: "Stopwatches") }
  let!(:note) { create(:note, job:, body: "Waited nine hours.") }

  it "sends the notes with their ids, the timeline and the invoice", :aggregate_failures do
    job.events.create!(kind: :arrived, description: "Arrived at Sirius B", occurred_at: 2.days.ago)
    create(:invoice_line, invoice: create(:invoice, job:), charge_type: :storage, description: "Storage, 4 days", amount: 300)
    details = JSON.parse(prompt.job_details[/\{.*\}/m])

    expect(details["notes"].sole).to include("id" => note.id, "text" => "Waited nine hours.")
    expect(details["timeline"].sole["event"]).to eq("Arrived at Sirius B")
    expect(details["invoice"]).to eq([{ "charge_type" => "storage", "description" => "Storage, 4 days", "credits" => 300 }])
  end

  it "says when there is no invoice" do
    expect(prompt.job_details).to include("Not invoiced yet")
  end

  it "sends charges recorded on a job in progress, and says they will be invoiced", :aggregate_failures do
    flying = create(:job, :in_transit)
    expect(build(:job_charge, job: flying).record).to eq(:added)
    details = JSON.parse(described_class.new(flying.reload).job_details[/\{.*\}/m])

    expect(details["notes"].sole).to include("source" => "additional_charge", "text" => "Bribe of 200 cr: Harbor master")
    expect(details["invoice"]).to eq(
      "status" => "Not invoiced yet", "added_on_delivery" => [{ "charge_type" => "bribe", "description" => "Harbor master", "credits" => 200 }]
    )
  end

  it "includes every fee rule" do
    expect(prompt.instructions).to include(*FeeSchedule.rules.values)
  end

  it "gets a new version when a fee rule changes" do
    before = described_class.version
    stub_const("FeeSchedule::DOCKING_RATE", 175)

    expect(described_class.version).not_to eq(before)
  end
end
