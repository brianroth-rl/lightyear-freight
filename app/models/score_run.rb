# One run of rake claude:score. Keeps the full instructions, so an older prompt version can
# always be read again.
#
# Each result is a hash: reference, group, outcome, expected, found, extra, rejected,
# cost_usd and error. Scoring::Marker explains the outcomes.
class ScoreRun < ApplicationRecord
  include Scored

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
end
