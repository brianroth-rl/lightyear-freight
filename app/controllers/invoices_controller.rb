class InvoicesController < ApplicationController
  before_action :set_invoice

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
