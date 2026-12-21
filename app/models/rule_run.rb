# One run of the rules: when it happened, what started it and what changed.
class RuleRun < ApplicationRecord
  # The schedule is hourly, so by now at least one run has been missed.
  OVERDUE_AFTER = 2.hours

  # startup is the catch-up when the Sidekiq worker starts.
  enum :started_by, { button: 0, change: 1, schedule: 2, startup: 3 }, prefix: true

  validates :opened_count, :resolved_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  def overdue?
    created_at < OVERDUE_AFTER.ago
  end
end
