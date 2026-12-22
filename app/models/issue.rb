# Something the operations manager should look at.
#
# open      waiting for a decision
# accepted  the manager agrees it is a problem
# dismissed the manager says it isn't, and why
# resolved  it went away by itself, such as an overdue invoice being paid
class Issue < ApplicationRecord
  # Found by RuleChecks. Claude finds the rest.
  RULE_KINDS = %w[late_job at_risk overdue_invoice missing_invoice].freeze

  belongs_to :job
  belongs_to :review, optional: true

  enum :kind, { late_job: 0, overdue_invoice: 1, missing_invoice: 2, unbilled_charge: 3, at_risk: 4 }
  enum :status, { open: 0, accepted: 1, dismissed: 2, resolved: 3 }, validate: true

  before_validation { self.dismissal_reason = nil unless dismissed? }

  validates :kind, :evidence, :arose_at, presence: true
  validates :charge_type, inclusion: { in: FeeSchedule::CHARGE_TYPES }, if: :unbilled_charge?
  validates :dismissal_reason, presence: true, length: { maximum: 255 }, if: :dismissed?

  # Jobs at risk first, soonest promise first, because there is still time to help them. Then the largest amount, and
  # then issues with no amount, oldest first.
  scope :ranked, -> { order(Arel.sql("issues.kind <> #{kinds[:at_risk]}, issues.amount IS NULL"), amount: :desc, arose_at: :asc, id: :asc) }
end
