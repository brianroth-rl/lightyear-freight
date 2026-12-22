# A company we deal with. Any account can buy, and one with items on its list also sells.
class Account < ApplicationRecord
  include DeliversJobs

  # The jobs it is the customer on, and pays for.
  has_many :jobs, foreign_key: :customer_id, inverse_of: :customer, dependent: :restrict_with_error
  # The jobs it supplies the cargo for.
  has_many :sales, class_name: "Job", foreign_key: :seller_id, inverse_of: :seller, dependent: :restrict_with_error
  has_many :invoices, through: :jobs
  has_many :items, -> { order(:name) }, dependent: :destroy, inverse_of: :account

  validates :name, presence: true, uniqueness: true
  validates :home_system, :contact_name, :contact_email, presence: true
  validates :payment_terms_days, numericality: { only_integer: true, greater_than: 0 }

  OWED_SQL = <<~SQL.squish.freeze
    (SELECT COALESCE(SUM(invoice_lines.amount), 0) FROM invoice_lines
     JOIN invoices ON invoices.id = invoice_lines.invoice_id JOIN jobs ON jobs.id = invoices.job_id
     WHERE jobs.customer_id = accounts.id AND invoices.paid_on IS NULL)
  SQL

  scope :selling, -> { where(id: Item.select(:account_id)) }
  scope :owing, -> { where(id: Job.joins(:invoice).merge(Invoice.unpaid).select(:customer_id)) }

  # These let the accounts table sort by numbers that aren't columns.
  ransacker(:jobs_count, type: :integer) { Arel.sql("(SELECT COUNT(*) FROM jobs WHERE jobs.customer_id = accounts.id)") }
  ransacker(:items_count, type: :integer) { Arel.sql("(SELECT COUNT(*) FROM items WHERE items.account_id = accounts.id)") }
  # Every item's name in one text, so searching for an item finds who sells it.
  ransacker(:item_names) { Arel.sql("(SELECT GROUP_CONCAT(items.name SEPARATOR '\n') FROM items WHERE items.account_id = accounts.id)") }
  ransacker(:owed, type: :integer) { Arel.sql(OWED_SQL) }

  # What tables may be filtered and sorted by. Ransack refuses anything else.
  def self.ransackable_attributes(_auth_object = nil)
    %w[name industry home_system contact_name jobs_count items_count item_names owed]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def self.ransackable_scopes(_auth_object = nil)
    %i[owing selling]
  end

  def sells?
    items.any?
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

  private

  def billed(invoices)
    InvoiceLine.joins(invoice: :job).where(jobs: { customer_id: id }).merge(invoices).sum(:amount)
  end
end
