# Something the operations manager should look at.
#
# open      waiting for a decision
# accepted  the manager agrees it is a problem
# dismissed the manager says it isn't, and why
# resolved  it went away by itself, such as an overdue invoice being paid
class Issue < ApplicationRecord
  belongs_to :job

  enum :kind, { late_job: 0, overdue_invoice: 1, missing_invoice: 2 }
  enum :status, { open: 0, accepted: 1, dismissed: 2, resolved: 3 }, validate: true

  before_validation { self.dismissal_reason = nil unless dismissed? }

  validates :kind, :evidence, :arose_at, presence: true
  validates :dismissal_reason, presence: true, length: { maximum: 255 }, if: :dismissed?

  # Largest amount first, then issues with no amount, oldest first.
  scope :ranked, -> { order(Arel.sql("issues.amount IS NULL"), amount: :desc, arose_at: :asc, id: :asc) }
end
