# One run of rake claude:score. Keeps the full instructions, so an older prompt version can
# always be read again.
#
# Each result is a hash: reference, group, outcome, expected, found, extra, rejected,
# cost_usd and error. Scoring::Marker explains the outcomes.
class ScoreRun < ApplicationRecord
  attribute :results, default: -> { [] }

  validates :model, :prompt_version, :instructions, presence: true

  def add(result)
    update!(results: results + [result])
  end

  def count(outcome)
    results.count { |result| result["outcome"] == outcome }
  end

  # Jobs with a charge to find, leaving out any where the call failed.
  def planted_count
    count("caught") + count("wrong_amount") + count("missed")
  end

  def trap_count
    count("avoided") + count("fooled")
  end

  def wrongly_flagged_count
    results.sum { |result| result["extra"].size }
  end

  def cost_usd
    results.sum { |result| result["cost_usd"].to_f }
  end

  def complete?
    results.size == planned_count && count("failed").zero?
  end
end
