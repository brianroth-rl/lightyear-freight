# Prepares payment reminders for overdue invoices: every morning (config/schedule.yml), when the worker starts, and
# when an invoice changes. It never sends anything, and is free and safe to repeat, so a failure can be retried.
class PaymentRemindersJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 3

  def perform
    Invoice.overdue.find_each { |invoice| PaymentReminder.prepare(invoice) }
  end
end
