class CustomersController < ApplicationController
  include TableSearch

  FILTERS = %i[name_or_contact_name_cont industry_eq home_system_eq owing].freeze
  JOB_FILTERS = %i[
    reference_or_cargo_or_pilot_name_cont status_eq destination_eq pilot_id_eq promised_at_gteq promised_at_by late
  ].freeze
  INVOICE_FILTERS = %i[number_or_job_reference_cont status_eq issued_on_gteq issued_on_lteq].freeze
  TABS = %w[jobs invoices].freeze

  def index
    @search = table_search(Customer.all, filters: FILTERS, sort: "name asc")
    @customers = table_page(@search.result)
    @job_counts = Job.group(:customer_id).count
    @amounts_owed = InvoiceLine.joins(invoice: :job).merge(Invoice.unpaid).group("jobs.customer_id").sum(:amount)
  end

  def show
    @customer = Customer.find(params[:id])
    @tab = params[:tab].presence_in(TABS) || "jobs"
    @tab == "jobs" ? load_jobs : load_invoices
  end

  private

  def load_jobs
    @search = table_search(@customer.jobs, filters: JOB_FILTERS, sort: "promised_at desc")
    @jobs = table_page(@search.result.includes(:customer, :pilot))
  end

  def load_invoices
    @search = table_search(Invoice.where(job_id: @customer.jobs.select(:id)), filters: INVOICE_FILTERS, sort: "issued_on desc")
    @invoices = table_page(@search.result.includes(:job, :lines))
  end
end
