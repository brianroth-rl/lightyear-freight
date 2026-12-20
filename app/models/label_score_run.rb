# One run of rake claude:score_labels. Each result is a hash: reference, outcome, truth, found,
# rejected, cost_usd and error. Scoring::LabelMarker explains the outcomes.
class LabelScoreRun < ApplicationRecord
  include Scored

  # Leaves out any jobs where the call failed.
  def marked_count
    results.size - count("failed")
  end
end
