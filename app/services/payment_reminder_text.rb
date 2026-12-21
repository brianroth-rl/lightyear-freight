# Writes a payment reminder from what's on the invoice, a little firmer each time. It says when the invoice was
# due and not how many days ago, so it stays true however long it waits for approval.
class PaymentReminderText
  include ActionView::Helpers::NumberHelper

  def initialize(invoice, stage)
    @invoice = invoice
    @stage = stage
  end

  def subject
    { "first" => "Invoice #{invoice.number} is past due",
      "second" => "Second reminder: invoice #{invoice.number} is past due",
      "final" => "Final reminder: invoice #{invoice.number} is past due" }.fetch(wording)
  end

  def body
    ["Dear #{invoice.job.customer.contact_name},", opening, last_reminder, request, "Kind regards,\nLightyear Freight"].compact.join("\n\n")
  end

  private

  attr_reader :invoice, :stage

  # Never calls itself a second or final reminder unless the customer has had one before.
  def wording
    return stage if previous

    "first"
  end

  def opening
    "Invoice #{invoice.number} for #{total}, for job #{invoice.job.reference} from #{invoice.job.origin} to " \
      "#{invoice.job.destination}, was due on #{date(invoice.due_on)}. We have no record of receiving your payment."
  end

  def last_reminder
    "We last wrote to you about this on #{date(previous.decided_at)}." if previous
  end

  def request
    { "first" => "If it has slipped your mind, please arrange payment when you can. If you have already paid, please tell us the date " \
                 "so we can find it.",
      "second" => "Please arrange payment this week. If something is holding it up, reply and tell us, so we can sort it out together.",
      "final" => "The invoice is now well past due. Please pay it in full straight away, or contact us today to tell us when you will." }.fetch(stage)
  end

  def previous
    return @previous if defined?(@previous)

    @previous = invoice.payment_reminders.sent.order(:decided_at).last
  end

  def total
    "#{number_with_delimiter(invoice.total)} credits"
  end

  def date(time)
    time.strftime("%-d %b %Y")
  end
end
