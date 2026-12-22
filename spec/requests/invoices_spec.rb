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
    expect(response.body).to include("Past due", money("1,000"), "Docking wait", "Waiting &lt;b&gt;around", money("450"), money("1,450"), "Not yet", "1 Crater Road")
    expect(links("Space Goat Dairy")).to eq([account_path(customer)])
    expect(links("LF-10")).to eq([job_path(job)])

    invoice.update!(paid_on: 9.days.ago)
    get invoice_path(invoice)
    expect(response.body).to include(9.days.ago.strftime("%-d %b %Y"))
    expect(response.body).not_to include("Past due")
  end

  it "is not found for an unknown number" do
    get invoice_path("INV-0")

    expect(response).to have_http_status(:not_found)
  end

  it "is linked from every page that mentions it", :aggregate_failures do
    RuleChecks.new.call
    issue = job.issues.overdue_invoice.sole
    review = create(:review, job:, status: :succeeded, findings: [])

    [root_path, job_path(job, tab: "invoice"), issue_path(issue), account_path(customer, tab: "invoices")].each do |page|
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

  describe "marking as paid" do
    def pay(paid_on) = patch(invoice_path(invoice), params: { invoice: { paid_on: } })

    it "records the date, clears the overdue issue on the next run, and can be undone", :aggregate_failures do
      RuleChecks.new.call
      pay(3.days.ago.to_date.to_s)
      expect(response).to redirect_to(invoice_path(invoice))
      expect(invoice.reload.paid_on).to eq(3.days.ago.to_date)
      RuleChecks.new.call
      expect(job.issues.overdue_invoice.sole).to be_resolved

      patch invoice_path(invoice), params: { unpaid: 1 }
      expect(invoice.reload).not_to be_paid
    end

    it "refuses a date that makes no sense", :aggregate_failures do
      { "" => "can&#39;t be blank", "soon" => "can&#39;t be blank", 2.days.from_now.to_date.to_s => "in the future",
        41.days.ago.to_date.to_s => "before the invoice was issued" }.each do |date, message|
        pay(date)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(message, "Past due")
        expect(invoice.reload).not_to be_paid
      end
    end
  end

  describe "adding a charge" do
    def add(**line)
      post invoice_lines_path(invoice), params: { invoice_line: { charge_type: "storage", description: "Storage, 5 days", amount: "300" }.merge(line) }
    end

    it "adds it to the total", :aggregate_failures do
      add
      follow_redirect!
      expect(response.body).to include("Charge added, with a note on job LF-10.", "Storage, 5 days", money("1,750"))

      add(charge_type: "redelivery", description: "", amount: "400")
      expect(invoice.lines.last).to have_attributes(charge_type: "redelivery", description: "Redelivery", amount: 400)
    end

    it "explains what is wrong, keeps what was typed and changes nothing", :aggregate_failures do
      [{ amount: "" }, { amount: "-5" }, { amount: "1.5" }, { amount: "99999999999" }, { charge_type: "teleport" }].each do |wrong|
        expect { add(**wrong) }.not_to change(InvoiceLine, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include('value="Storage, 5 days"', 'role="alert"', money("1,450"))
      end
    end

    it "puts a note on the job that links to the invoice", :aggregate_failures do
      add
      add(charge_type: "redelivery", description: "", amount: "400")
      expect(job.notes.order(:id).pluck(:source, :author_name, :body)).to eq(
        [["system_note", "System", "Storage charge of 300 cr added to INV-10: Storage, 5 days"],
         ["system_note", "System", "Redelivery charge of 400 cr added to INV-10"]]
      )

      get job_path(job)
      note = Nokogiri::HTML(response.body).at_css("#notes li")
      expect(note.text.squish).to include("System", "Storage charge of 300 credits added to INV-10: Storage, 5 days")
      expect(note.at_css("a")["href"]).to eq("/invoices/INV-10")
      expect(Nokogiri::HTML(response.body).css("select[name='note[source]'] option").pluck("value")).to eq(%w[pilot dispatcher customer_call])
    end

    it "keeps its note out of what Claude reads", :aggregate_failures do
      add
      post job_reviews_path(job)
      expect(flash[:alert]).to include("no notes for Claude to read")
      expect(job.reviews).to be_empty
    end

    it "adds neither the charge nor the note if one of them fails", :aggregate_failures do
      allow_any_instance_of(Note).to receive(:save!).and_raise(ActiveRecord::RecordInvalid)
      line = InvoiceLine.new(invoice_id: invoice.id, charge_type: "storage", description: "Storage", amount: 300)

      expect { Invoice.find(invoice.id).add_charge(line) }.to raise_error(ActiveRecord::RecordInvalid)
      expect(invoice.lines.count).to eq(2)
    end

    describe "with a description suggested by Claude" do
      it "fills in the description and saves nothing", :aggregate_failures do
        create(:note, job:, body: "They asked us to hold it for five days.")
        request = stub_claude(text: { description: "Storage at your request,\n 5 days" }.to_json)
                  .with { |sent| ["hold it for five days", "keep it cold", "75 credits per day"].all? { |text| sent.body.include?(text) } }

        expect { post invoice_lines_path(invoice), params: { draft: "1", invoice_line: { charge_type: "storage", description: "keep it cold", amount: "" } } }
          .not_to(change { [InvoiceLine.count, Note.count] })
        expect(request).to have_been_requested.once
        expect(response.body).to include('value="Storage at your request, 5 days"', "Claude wrote this draft for $0.0140", '<option selected="selected" value="storage">')
      end

      it "replaces only the fields when there is JavaScript", :aggregate_failures do
        stub_claude_stream([{ type: "text", text: { description: "Storage, 5 days" }.to_json }])
        post invoice_lines_path(invoice), params: { draft: "1", draft_token: "b" * 32, invoice_line: { charge_type: "storage", description: "", amount: "75" } }, as: :turbo_stream
        expect(response.body).to include('target="draft_fields"', 'value="Storage, 5 days"', 'value="75"', "Claude wrote this draft")
      end

      it "explains a problem and keeps what was typed", :aggregate_failures do
        stub_claude_error(500, "Overloaded")
        post invoice_lines_path(invoice), params: { draft: "1", invoice_line: { charge_type: "storage", description: "Cold store", amount: "75" } }
        expect(response.body).to include("Claude returned an error (500)", 'value="Cold store"', 'value="75"')

        invoice.update!(paid_on: Date.current)
        post invoice_lines_path(invoice), params: { draft: "1", invoice_line: { charge_type: "storage", description: "", amount: "" } }
        expect(flash[:alert]).to include("This invoice is paid")
        expect(a_request(:post, ClaudeHelpers::CLAUDE_URL)).to have_been_made.once
      end
    end

    it "isn't possible once the invoice is paid", :aggregate_failures do
      invoice.update!(paid_on: Date.current)
      expect { add }.not_to change(InvoiceLine, :count)
      follow_redirect!
      expect(response.body).to include("This invoice is paid")
      expect(response.body).not_to include("Add charge</button>")
    end
  end
end
