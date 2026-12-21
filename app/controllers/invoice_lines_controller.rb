class InvoiceLinesController < ApplicationController
  before_action :set_invoice_and_line

  def create
    return suggest_description if params[:draft]

    @line.description = @line.charge_type.to_s.humanize if @line.description.blank?
    case @invoice.add_charge(@line)
    when :added
      # The issue and the payment reminder for an overdue invoice both show its total.
      PaymentRemindersJob.perform_later
      RuleChecksJob.perform_later("change")
      redirect_to invoice_path(@invoice), notice: "Charge added, with a note on job #{@invoice.job.reference}."
    when :paid then refuse_paid
    else render "invoices/show", status: :unprocessable_entity
    end
  end

  private

  def set_invoice_and_line
    @invoice = Invoice.for_page(params[:invoice_id])
    @line = InvoiceLine.new(params.require(:invoice_line).permit(:charge_type, :description, :amount).merge(invoice_id: @invoice.id))
  end

  def refuse_paid
    redirect_to invoice_path(@invoice), alert: "This invoice is paid, so charges can't be added."
  end

  # Fills in the description and shows the form again. Nothing is saved.
  def suggest_description
    return refuse_paid if @invoice.paid?

    @draft = Drafting::DescribeCharge.new(@line, @invoice).call
    render "invoices/show"
  rescue ClaudeCall::Failed => e
    @draft_error = e.message
    render "invoices/show", status: :unprocessable_entity
  end
end
