require "rails_helper"

RSpec.describe "Job charges" do
  let(:job) { create(:job, :in_transit, reference: "LF-20", destination: "Kessel", quoted_price: 1_000) }

  def add(to: job, **charge)
    post job_charges_path(to), params: { job_charge: { charge_type: "bribe", description: "Harbor master", amount: "200" }.merge(charge) }
  end

  def page = Nokogiri::HTML(response.body)

  def deliver
    create(:job_event, job:, occurred_at: 2.hours.ago)
    step = JobStep.new(job, "deliver", occurred_at: 1.hour.ago)
    expect(step.save).to be(true)
  end

  it "adds a charge and a note to a job in progress", :aggregate_failures do
    add
    expect(response).to redirect_to(job_path(job, tab: "invoice", anchor: "details"))
    expect(job.charges.sole).to have_attributes(charge_type: "bribe", description: "Harbor master", amount: 200)
    expect(job.notes.sole).to have_attributes(source: "additional_charge", author_name: "System", body: "Bribe of 200 cr: Harbor master")

    get job_path(job, tab: "invoice")
    expect(page.at_css("#invoice table").text.squish).to eq("Freight, Vega to Kessel 1,000 credits Bribe: Harbor master 200 credits Total 1,200 credits")
    expect(page.css("details").pluck("id", "open")).to eq([["add-charge", nil]])
    get job_path(job)
    expect(page.at_css("#notes li").text.squish).to include("Additional charge", "System", "Bribe of 200 credits: Harbor master")
    expect(page.css("select[name='note[source]'] option").pluck("value")).to eq(%w[pilot dispatcher customer_call])
  end

  it "works on scheduled and docked jobs, but not on finished ones", :aggregate_failures do
    docked = create(:job, :in_transit)
    create(:job_event, job: docked, kind: :docked)
    [create(:job), docked].each { |open| expect { add(to: open) }.to change(open.charges, :count).by(1) }

    [create(:job, :delivered), create(:job, status: :cancelled)].each do |finished|
      expect { add(to: finished) }.not_to(change { [JobCharge.count, Note.count] })
      expect(flash[:alert]).to include("no longer in progress")
      get job_path(finished, tab: "invoice")
      expect(page.at_css("#add-charge")).to be_nil
      expect(page.at_css("#invoice").text.squish).to eq("Invoice Not invoiced.")
    end
  end

  it "explains a problem and keeps what was typed", :aggregate_failures do
    [{ amount: "" }, { amount: "-5" }, { amount: "1.5" }, { amount: "99999999999" }, { charge_type: "freight" }, { description: " " }].each do |wrong|
      expect { add(**wrong) }.not_to(change { [JobCharge.count, Note.count] })
      expect(response).to have_http_status(:unprocessable_entity)
    end
    add(amount: "", description: "Toll <b>gate</b>")
    expect(page.at_css("#add-charge[open] [role=alert]").text).to include("Amount is not a number")
    expect(page.at_css("#job_charge_description")["value"]).to eq("Toll <b>gate</b>")
    expect(page.at_css("#details [aria-current=page]").text).to start_with("Invoice")
  end

  it "puts the charges on the invoice in a section of their own", :aggregate_failures do
    add
    add(charge_type: "docking_fee", description: "Bay 12 at Kessel", amount: "150")
    get new_job_step_path(job.tap { |flying| create(:job_event, job: flying, occurred_at: 3.hours.ago) }, name: "deliver")
    expect(response.body).to include(money("350"), "in additional charges")

    deliver
    expect(job.reload.invoice.total).to eq(1_350)
    expect(job.invoice.lines.order(:id).pluck(:charge_type, :description, :amount)).to eq(
      [["freight", "Freight, Vega to Kessel", 1_000], ["bribe", "Harbor master", 200], ["docking_fee", "Bay 12 at Kessel", 150]]
    )

    get invoice_path(job.invoice)
    section = page.at_css("tbody#additional-charges").text.squish
    expect(section).to eq("Additional charges Bribe Harbor master 200 credits Extra docking fee Bay 12 at Kessel 150 credits Additional charges subtotal 350 credits")
    expect(page.at_css("tfoot").text.squish).to eq("Total 1,350 credits")
    get job_path(job, tab: "invoice")
    expect(page.at_css("#invoice").text).to include("INV-20", "Bribe: Harbor master")
    expect(page.at_css("#add-charge")).to be_nil
  end

  it "leaves the section off an invoice for freight alone" do
    get invoice_path(create(:invoice_line).invoice)
    expect(response.body).not_to include("Additional charges")
  end

  it "still shows the charges on a cancelled job, which is never invoiced", :aggregate_failures do
    add
    job.cancelled!
    get job_path(job, tab: "invoice")
    expect(page.at_css("#invoice").text).to include("Harbor master", "never invoiced")
    expect(page.at_css("#invoice").text).not_to include("Freight")
    expect(page.at_css("#add-charge")).to be_nil
  end

  it "lets a review bill a bribe that isn't on the invoice, at cost", :aggregate_failures do
    delivered = create(:job, :delivered)
    create(:invoice_line, invoice: create(:invoice, job: delivered))
    note = create(:note, job: delivered, body: "Slipped customs 320 credits.")
    stub_claude(text: { findings: [{ quote: "Slipped customs 320 credits.", note_id: note.id, explanation: "Paid for them.", charge_type: "bribe", quantity: 320 }] }.to_json)

    UnbilledCharges::RunReview.new(create(:review, job: delivered)).call
    expect(delivered.issues.sole).to have_attributes(charge_type: "bribe", amount: 320, calculation: "Billed at cost")
  end
end
