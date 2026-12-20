require "rails_helper"

RSpec.describe "Invoices" do
  let(:customer) { create(:customer, name: "Space Goat Dairy", address: "1 Crater Road") }
  let(:job) { create(:job, :delivered, customer:, reference: "LF-10") }
  let!(:invoice) { create(:invoice, job:, number: "INV-10", issued_on: 40.days.ago, due_on: 10.days.ago) }

  before do
    create(:invoice_line, invoice:, amount: 1_000)
    create(:invoice_line, invoice:, charge_type: :docking_wait, description: "Waiting <b>around</b>", amount: 450)
  end

  # Where the links with this text go.
  def links(text)
    Nokogiri::HTML(response.body).css("main a").select { |link| link.text.include?(text) }.pluck("href")
  end

  it "shows the charges, the dates and who it is for", :aggregate_failures do
    get invoice_path(invoice)

    expect(request.path).to eq("/invoices/INV-10")
    expect(response.body).to include("Overdue", money("1,000"), "Docking wait", "Waiting &lt;b&gt;around", money("450"), money("1,450"), "Not yet", "1 Crater Road")
    expect(links("Space Goat Dairy")).to eq([customer_path(customer)])
    expect(links("LF-10")).to eq([job_path(job)])

    invoice.update!(paid_on: Date.new(2026, 5, 4))
    get invoice_path(invoice)
    expect(response.body).to include("4 May 2026")
    expect(response.body).not_to include("Overdue")
  end

  it "is not found for an unknown number" do
    get invoice_path("INV-0")

    expect(response).to have_http_status(:not_found)
  end

  it "is linked from every page that mentions it", :aggregate_failures do
    RuleChecks.new.call
    issue = job.issues.overdue_invoice.sole
    review = create(:review, job:, status: :succeeded, findings: [])

    [root_path, job_path(job), issue_path(issue), customer_path(customer, tab: "invoices")].each do |page|
      get page
      expect(links("INV-10")).to be_present.and(all(eq("/invoices/INV-10"))), page
    end
    get job_path(job)
    expect(links("View issue")).to include(issue_path(issue))
    get review_path(review)
    expect(links("the invoice")).to eq(["/invoices/INV-10"])
  end

  it "is linked from the message after a delivery" do
    flying = create(:job, :in_transit, reference: "LF-11")
    create(:job_event, job: flying, occurred_at: 2.hours.ago)
    post job_steps_path(flying), params: { name: "deliver", step: { occurred_at: 1.hour.ago.to_s }, note: { source: "pilot", author_name: "Rey", body: "" } }
    follow_redirect!

    expect(Nokogiri::HTML(response.body).at_css("[role=status] a")["href"]).to eq("/invoices/INV-11")
  end
end
