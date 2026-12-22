class AccountsController < ApplicationController
  include TableSearch

  FILTERS = %i[name_or_contact_name_or_item_names_cont industry_eq home_system_eq selling owing].freeze
  JOB_FILTERS = %i[
    reference_or_cargo_or_pilot_name_cont reference_or_cargo_or_customer_name_or_pilot_name_cont
    status_eq destination_eq pilot_id_eq seller_id_eq promised_at_gteq promised_at_by late
  ].freeze
  INVOICE_FILTERS = %i[number_or_job_reference_cont status_eq issued_on_gteq issued_on_lteq].freeze

  def index
    @search = table_search(Account.all, filters: FILTERS, sort: "name asc")
    @accounts = table_page(@search.result)
    @job_counts = Job.group(:customer_id).count
    @item_counts = Item.group(:account_id).count
    @amounts_owed = InvoiceLine.joins(invoice: :job).merge(Invoice.unpaid).group("jobs.customer_id").sum(:amount)
  end

  def show
    @account = Account.find(params[:id])
    @tabs = [*(%w[items sales] if @account.sells?), "purchases", "invoices"]
    @tab = params[:tab].presence_in(@tabs) || @tabs.first
    case @tab
    when "sales" then load_jobs(@account.sales)
    when "purchases" then load_jobs(@account.jobs)
    when "invoices" then load_invoices
    end
  end

  private

  def load_jobs(jobs)
    @search = table_search(jobs, filters: JOB_FILTERS, sort: "promised_at desc")
    @jobs = table_page(@search.result.includes(:customer, :seller, :pilot))
  end

  def load_invoices
    @search = table_search(Invoice.where(job_id: @account.jobs.select(:id)), filters: INVOICE_FILTERS, sort: "issued_on desc")
    @invoices = table_page(@search.result.includes(:job, :lines))
  end
end
