# Payment reminders for the manager to edit, approve or dismiss. Approving one only records it as sent.
class PaymentRemindersController < ApplicationController
  include TableSearch

  FILTERS = %i[invoice_number_or_invoice_job_customer_name_cont stage_eq].freeze
  STATUSES = PaymentReminder.statuses.keys.freeze

  before_action :set_reminder, only: %i[show update]

  def index
    @status = params[:status].presence_in(STATUSES) || "waiting"
    @counts = PaymentReminder.group(:status).count
    @search = table_search(PaymentReminder.where(status: @status), filters: FILTERS, sort: "invoice_due_on asc")
    @reminders = table_page(@search.result.includes(invoice: { job: :customer }))
  end

  def show; end

  def update
    case result = change_reminder
    when :saved then redirect_after_saving
    when :closed
      redirect_to payment_reminder_path(@reminder), alert: "That reminder has changed since you opened it, so nothing was saved."
    else
      @amount_changed = result == :amount_changed
      render :show, status: :unprocessable_content
    end
  end

  private

  def set_reminder
    @reminder = PaymentReminder.includes(invoice: [:lines, { job: :customer }]).find(params[:id])
  end

  def change_reminder
    case params[:decision]
    when "dismiss" then @reminder.dismiss
    when "restore" then @reminder.restore
    else
      form = params.require(:payment_reminder)
      @reminder.revise(form.permit(:subject, :body), amount: form[:amount], send: params[:decision] == "send")
    end
  end

  def redirect_after_saving
    number = @reminder.invoice.number
    flash[:invoice_number] = number
    case params[:decision]
    when "send" then redirect_to payment_reminders_path, notice: "Reminder for #{number} recorded as sent."
    when "dismiss" then redirect_to payment_reminders_path, notice: "Reminder for #{number} dismissed."
    when "restore" then redirect_to payment_reminder_path(@reminder), notice: "Reminder for #{number} is waiting for approval again."
    else redirect_to payment_reminder_path(@reminder), notice: "Changes saved."
    end
  end
end
