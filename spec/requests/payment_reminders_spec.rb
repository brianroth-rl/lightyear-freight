require "rails_helper"

RSpec.describe "Payment reminders" do
  let(:goats) { overdue("Space Goat Dairy", "INV-20", 40, 900) }
  let(:lamps) { overdue("Slow Light Lamps", "INV-21", 15, 1_200) }
  let(:reminder) { goats.payment_reminders.sole }

  before do
    goats
    lamps
    PaymentRemindersJob.perform_now
  end

  def overdue(name, number, days, amount)
    job = create(:job, :delivered, customer: create(:customer, name:))
    create(:invoice, job:, number:, issued_on: (days + 30).days.ago, due_on: days.days.ago).tap { |invoice| create(:invoice_line, invoice:, amount:) }
  end

  def page = Nokogiri::HTML(response.body)

  def found(**params)
    get payment_reminders_path(params)
    expect(response).to have_http_status(:ok)
    assigns(:reminders).map { |found| found.invoice.number }
  end

  # Sends what the open page would send.
  def submit(decision = nil, amount: reminder.amount, **text)
    patch payment_reminder_path(reminder), params: { decision:, payment_reminder: { subject: reminder.subject, body: reminder.body.gsub("\n", "\r\n"), amount: }.merge(text) }
  end

  it "lists what is waiting, most overdue first, and filters", :aggregate_failures do
    expect(found).to eq(%w[INV-20 INV-21])
    expect(page.at_css("tbody tr").text.squish).to include("INV-20 Space Goat Dairy 30 days", "40 days ago", "900")
    expect(found(q: { invoice_number_or_invoice_job_customer_name_cont: "lamps" })).to eq(["INV-21"])
    expect(found(q: { stage_eq: PaymentReminder.stages["final"] })).to eq(["INV-20"])
    expect(found(status: "sent")).to be_empty
    expect(response.body).to include("No sent reminders.", "Waiting (2)")
  end

  it "sorts by every heading, both ways", :aggregate_failures do
    lamps.payment_reminders.sole.update!(prepared_on: 1.day.ago)
    { invoice_number: %w[INV-20 INV-21], invoice_job_customer_name: %w[INV-21 INV-20], stage: %w[INV-21 INV-20],
      invoice_due_on: %w[INV-20 INV-21], prepared_on: %w[INV-21 INV-20], amount: %w[INV-20 INV-21] }.each do |column, order|
      expect(found(q: { s: "#{column} asc" })).to eq(order), column.to_s
      expect(found(q: { s: "#{column} desc" })).to eq(order.reverse), column.to_s
    end
  end

  it "is linked from the home page and its invoice", :aggregate_failures do
    get root_path
    expect(page.at_css("main a[href='/payment_reminders']").text).to eq("2 payment reminders")
    get invoice_path(goats)
    expect(page.at_css("#payment-reminders a")["href"]).to eq(payment_reminder_path(reminder))
    get invoice_path(create(:invoice))
    expect(page.at_css("#payment-reminders")).to be_nil
  end

  it "approves one without changing its text", :aggregate_failures do
    submit("send")
    follow_redirect!
    expect(response.body).to include("recorded as sent.", "Sent (1)")
    expect(reminder.reload).to have_attributes(status: "sent", edited: false, decided_at: be_present)

    get payment_reminder_path(reminder)
    expect(response.body).to include("Recorded as sent on")
    expect(page.at_css("textarea")).to be_nil
    submit("send", body: "Something else")
    follow_redirect!
    expect(response.body).to include("has changed since you opened it")
    expect(reminder.reload.body).not_to eq("Something else")
  end

  it "saves edits, and approves with them", :aggregate_failures do
    submit(body: "Please pay <b>now</b>.")
    follow_redirect!
    expect(page.at_css("textarea").text.strip).to eq("Please pay <b>now</b>.")
    expect(reminder.reload).to be_waiting
    submit("send", subject: "Hello")
    expect(reminder.reload).to have_attributes(status: "sent", subject: "Hello", edited: true)
    get payment_reminder_path(reminder)
    expect(response.body).to include("&lt;b&gt;now&lt;/b&gt;")
  end

  it "refuses empty text and keeps what was typed", :aggregate_failures do
    submit("send", subject: "", body: "Typed")
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Subject can&#39;t be blank", "Typed")
    expect(reminder.reload).to be_waiting
  end

  it "makes the manager look again if the total has changed", :aggregate_failures do
    create(:invoice_line, invoice: goats, charge_type: :storage, amount: 100)
    submit("send", body: "You owe 900.")
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("the invoice total is now", "You owe 900.")
    expect(page.at_css("input[name='payment_reminder[amount]']")["value"]).to eq("1000")
    expect(reminder.reload).to be_waiting

    submit("send", amount: 1_000, body: "You owe 1,000.")
    expect(reminder.reload).to have_attributes(status: "sent", amount: 1_000, body: "You owe 1,000.")
  end

  it "dismisses one, and can put it back", :aggregate_failures do
    patch payment_reminder_path(reminder), params: { decision: "dismiss" }
    expect(reminder.reload).to be_dismissed
    get payment_reminder_path(reminder)
    expect(page.at_css("main button").text).to eq("Restore")
    patch payment_reminder_path(reminder), params: { decision: "restore" }
    expect(reminder.reload).to be_waiting
  end

  it "prepares again after a payment is undone or a charge is added", :aggregate_failures do
    patch invoice_path(goats), params: { invoice: { paid_on: Date.current.to_s } }
    expect(reminder.reload).to be_withdrawn
    expect { patch invoice_path(goats), params: { unpaid: 1 } }.to have_enqueued_job(PaymentRemindersJob)
    expect { post invoice_lines_path(goats), params: { invoice_line: { charge_type: "storage", description: "", amount: "50" } } }
      .to have_enqueued_job(PaymentRemindersJob)
  end
end
