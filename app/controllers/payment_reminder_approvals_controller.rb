# Approves the payment reminders ticked in the list, just as they are. Like approving one, it only records them as sent.
class PaymentReminderApprovalsController < ApplicationController
  def create
    reminders = PaymentReminder.includes(:invoice).where(id: params[:reminder_ids]).order(:id)
    sent, held = reminders.partition { |reminder| approve(reminder) == :saved }

    redirect_to payment_reminders_path(request.query_parameters.slice("q")), notice: notice_for(sent), alert: alert_for(sent, held)
  end

  private

  # The amount is the one shown in the list, so a reminder isn't approved if its invoice has changed since.
  def approve(reminder)
    reminder.revise({}, amount: params.dig(:amounts, reminder.id.to_s), send: true)
  end

  def notice_for(sent)
    "#{helpers.pluralize(sent.size, 'reminder')} recorded as sent." if sent.any?
  end

  def alert_for(sent, held)
    return "Tick at least one reminder to approve." if sent.empty? && held.empty?
    return if held.empty?

    numbers = held.map { |reminder| reminder.invoice.number }.to_sentence
    "Not approved: #{numbers}. The reminder or its invoice has changed since the list was opened. Open it to check it."
  end
end
