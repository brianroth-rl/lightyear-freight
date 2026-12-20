class Invoice < ApplicationRecord
  belongs_to :job
  has_many :lines, class_name: "InvoiceLine", dependent: :destroy

  validates :number, presence: true, uniqueness: true
  validates :issued_on, :due_on, presence: true

  scope :unpaid, -> { where(paid_on: nil) }
  scope :overdue, -> { unpaid.where(due_on: ...Date.current) }

  # Keep this in step with #paid? and #overdue?
  ransacker :status, type: :string do |parent|
    invoices = parent.table
    Arel::Nodes::Case.new
                     .when(invoices[:paid_on].not_eq(nil)).then(Arel::Nodes.build_quoted("paid"))
                     .when(invoices[:due_on].lt(Date.current)).then(Arel::Nodes.build_quoted("overdue"))
                     .else(Arel::Nodes.build_quoted("unpaid"))
  end

  ransacker(:total, type: :integer) { Arel.sql("(SELECT COALESCE(SUM(amount), 0) FROM invoice_lines WHERE invoice_id = invoices.id)") }

  def self.ransackable_attributes(_auth_object = nil)
    %w[number issued_on due_on status total]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[job]
  end

  def to_param
    number
  end

  def total
    lines.sum(&:amount)
  end

  def paid?
    paid_on.present?
  end

  # Due today is not overdue yet.
  def overdue?
    !paid? && due_on < Date.current
  end
end
