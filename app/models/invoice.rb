class Invoice < ApplicationRecord
  belongs_to :job
  has_many :lines, class_name: "InvoiceLine", dependent: :destroy

  validates :number, presence: true, uniqueness: true
  validates :issued_on, :due_on, presence: true

  scope :unpaid, -> { where(paid_on: nil) }
  scope :overdue, -> { unpaid.where(due_on: ...Date.current) }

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
