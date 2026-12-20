# One click of "Run rules": when it happened and what changed.
class RuleRun < ApplicationRecord
  validates :opened_count, :resolved_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
