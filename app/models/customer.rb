class Customer < ApplicationRecord
  has_many :jobs, dependent: :restrict_with_error
  has_many :invoices, through: :jobs

  validates :name, presence: true, uniqueness: true
  validates :home_system, :contact_name, :contact_email, presence: true
  validates :payment_terms_days, numericality: { only_integer: true, greater_than: 0 }

  OWED_SQL = <<~SQL.squish.freeze
    (SELECT COALESCE(SUM(invoice_lines.amount), 0) FROM invoice_lines
     JOIN invoices ON invoices.id = invoice_lines.invoice_id JOIN jobs ON jobs.id = invoices.job_id
     WHERE jobs.customer_id = customers.id AND invoices.paid_on IS NULL)
  SQL

  scope :owing, -> { where(id: Job.joins(:invoice).merge(Invoice.unpaid).select(:customer_id)) }

  # These let the customers table sort by numbers that aren't columns.
  ransacker(:jobs_count, type: :integer) { Arel.sql("(SELECT COUNT(*) FROM jobs WHERE jobs.customer_id = customers.id)") }
  ransacker(:owed, type: :integer) { Arel.sql(OWED_SQL) }

  # What tables may be filtered and sorted by. Ransack refuses anything else.
  def self.ransackable_attributes(_auth_object = nil)
    %w[name industry home_system contact_name jobs_count owed]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def self.ransackable_scopes(_auth_object = nil)
    %i[owing]
  end

  def amount_billed
    billed(Invoice.all)
  end

  def amount_owed
    billed(Invoice.unpaid)
  end

  def amount_overdue
    billed(Invoice.overdue)
  end

  # A whole percentage of delivered jobs, or nil if nothing has been delivered yet.
  def on_time_percent
    delivered = jobs.delivered.count
    ((delivered - jobs.delivered.late.count) * 100.0 / delivered).round if delivered.positive?
  end

  private

  def billed(invoices)
    InvoiceLine.joins(invoice: :job).where(jobs: { customer_id: id }).merge(invoices).sum(:amount)
  end
end
