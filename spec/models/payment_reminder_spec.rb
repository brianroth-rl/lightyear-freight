require "rails_helper"

RSpec.describe PaymentReminder do
  let(:customer) { create(:customer, contact_name: "Pat Nebula") }
  let!(:invoice) { overdue(1) }

  def overdue(days)
    job = create(:job, :delivered, customer:)
    create(:invoice, job:, issued_on: (days + 30).days.ago, due_on: days.days.ago).tap { |made| create(:invoice_line, invoice: made, amount: 1_650) }
  end

  def run = PaymentRemindersJob.perform_now

  def reminders(of = invoice) = of.payment_reminders.order(:stage).pluck(:stage, :status)

  it "prepares only the reminder that fits how late each invoice is", :aggregate_failures do
    expected = { 0 => [], 1 => ["first"], 13 => ["first"], 14 => ["second"], 29 => ["second"], 30 => ["final"], 98 => ["final"] }
    invoices = expected.keys.index_with { |days| overdue(days) }
    paid = overdue(20)
    paid.update!(paid_on: Date.current)
    2.times { run }

    expect(invoices.transform_values { |made| made.payment_reminders.pluck(:stage) }).to eq(expected)
    expect(paid.payment_reminders).to be_empty
    expect(described_class.waiting.count).to eq(7)
  end

  it "states the facts, with nothing left to fill in", :aggregate_failures do
    described_class.prepare(invoice)
    reminder = invoice.payment_reminders.sole

    expect(reminder).to have_attributes(subject: "Invoice #{invoice.number} is past due", amount: 1_650, edited: false)
    expect(reminder.body).to include("Dear Pat Nebula,", "1,650 credits", invoice.job.reference, invoice.due_on.strftime("%-d %b %Y"))
    expect(reminder.body).not_to match(/[\[\]{}]|last wrote/)
  end

  it "gets firmer, and mentions an earlier reminder only if one was sent", :aggregate_failures do
    late = overdue(40)
    described_class.prepare(late)
    expect(late.payment_reminders.sole).to have_attributes(subject: "Invoice #{late.number} is past due", body: include("well past due"))
    expect(late.payment_reminders.sole.body).not_to include("last wrote")

    described_class.prepare(invoice)
    invoice.payment_reminders.sole.revise({}, amount: 1_650, send: true)
    sent_on = Date.current.strftime("%-d %b %Y")
    travel_to(13.days.from_now) { run }
    second = invoice.payment_reminders.stage_second.sole
    expect(second).to have_attributes(status: "waiting", subject: start_with("Second reminder"), body: include("We last wrote to you about this on #{sent_on}."))
  end

  it "withdraws one that is overtaken by the next", :aggregate_failures do
    run
    expect(reminders).to eq([%w[first waiting]])
    travel_to(13.days.from_now) { run }
    expect(reminders).to eq([%w[first withdrawn], %w[second waiting]])
  end

  it "drops out when the invoice is paid, and comes back if that is undone", :aggregate_failures do
    run
    invoice_reminder = invoice.payment_reminders.sole
    invoice.update!(paid_on: Date.current)
    expect(reminders).to eq([%w[first withdrawn]])
    expect(invoice_reminder.revise({}, amount: 1_650, send: true)).to eq(:closed)

    invoice.update!(paid_on: nil)
    run
    expect(reminders).to eq([%w[first waiting]])
  end

  it "never changes one that was edited, sent or dismissed", :aggregate_failures do
    run
    reminder = invoice.payment_reminders.sole
    expect(reminder.revise({ body: "Pay up, please." }, amount: 1_650)).to eq(:saved)
    run
    expect(reminder.reload).to have_attributes(body: "Pay up, please.", status: "waiting", edited: true)

    reminder.dismiss
    run
    expect(reminder.reload).to be_dismissed
    expect(reminder.restore).to eq(:saved)
    reminder.revise({}, amount: 1_650, send: true)
    run
    expect(reminder.reload).to be_sent
    expect([reminder.dismiss, reminder.restore, reminder.revise({ body: "No" }, amount: 1_650)]).to all(eq(:closed))
    expect(reminder.reload.body).to eq("Pay up, please.")
  end

  it "won't restore one that no longer fits" do
    run
    reminder = invoice.payment_reminders.sole
    reminder.dismiss
    travel_to(13.days.from_now) { expect(reminder.restore).to eq(:closed) }
  end

  it "rewrites the amount when a charge is added", :aggregate_failures do
    run
    create(:invoice_line, invoice:, charge_type: :storage, amount: 350)
    reminder = invoice.payment_reminders.sole
    expect(reminder.revise({}, amount: 1_650, send: true)).to eq(:amount_changed)
    expect(reminder.reload).to be_waiting

    run
    expect(reminder.reload).to have_attributes(amount: 2_000, body: include("2,000 credits"), edited: false)
  end
end
