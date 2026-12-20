class CustomersController < ApplicationController
  def index
    @customers = Customer.order(:name).page(params[:page])
    @job_counts = Job.group(:customer_id).count
    @amounts_owed = InvoiceLine.joins(invoice: :job).merge(Invoice.unpaid).group("jobs.customer_id").sum(:amount)
  end

  def show
    @customer = Customer.find(params[:id])
    @jobs = @customer.jobs.includes(:customer, :pilot).newest_first.page(params[:jobs_page])
    @invoices = @customer.invoices.includes(:job, :lines).order(issued_on: :desc, id: :desc).page(params[:invoices_page])
  end
end
