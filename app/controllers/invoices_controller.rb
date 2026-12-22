class InvoicesController < ApplicationController
  include TableSearch

  FILTERS = %i[number_or_job_reference_or_job_customer_name_cont issued_on_gteq issued_on_lteq].freeze
  # Each tab's label. Outstanding invoices include the ones past due.
  LISTS = { "outstanding" => "Outstanding", "overdue" => "Past due", "paid" => "Paid", "all" => "All" }.freeze

  before_action :set_invoice, only: %i[show update]

  def index
    @list = params[:status].presence_in(LISTS.keys) || "outstanding"
    @search = table_search(listed_invoices, filters: FILTERS, sort: @list.in?(%w[outstanding overdue]) ? "due_on asc" : "issued_on desc")
    @invoices = table_page(@search.result.includes(:lines, job: :customer))
    @outstanding = Invoice.unpaid.billed
    @overdue = Invoice.overdue.billed
    @received = Invoice.where(paid_on: 30.days.ago.to_date..).billed
    @reminders_waiting = PaymentReminder.waiting.count
  end

  def show
    @line = InvoiceLine.new
  end

  # Marks the invoice as paid on a date, or as unpaid again.
  def update
    return mark_unpaid if params[:unpaid]

    @invoice.paid_on = params.dig(:invoice, :paid_on)
    if @invoice.save(context: :payment)
      RuleChecksJob.perform_later("change")
      redirect_to invoice_path(@invoice), notice: "#{@invoice.number} marked as paid."
    else
      @invoice.restore_attributes
      @line = InvoiceLine.new
      render :show, status: :unprocessable_content
    end
  end

  private

  def listed_invoices
    case @list
    when "outstanding" then Invoice.unpaid
    when "overdue" then Invoice.overdue
    when "paid" then Invoice.where.not(paid_on: nil)
    else Invoice.all
    end
  end

  def set_invoice
    @invoice = Invoice.for_page(params[:id])
  end

  def mark_unpaid
    @invoice.update!(paid_on: nil, payment_undone_at: Time.current)
    PaymentRemindersJob.perform_later
    RuleChecksJob.perform_later("change")
    redirect_to invoice_path(@invoice), notice: "#{@invoice.number} marked as unpaid."
  end
end
