# One run of rake claude:score_bookings. Each result is a hash: name, outcome (right, wrong or failed),
# problems, refused, calls, reply, cost_usd and error. Scoring::BookingMarker explains the problems.
class BookingScoreRun < ApplicationRecord
  include Scored

  # Leaves out any requests where a call failed.
  def marked_count
    results.size - count("failed")
  end

  def problem_count(kind)
    results.sum { |result| result["problems"].count { |problem| problem["kind"] == kind } }
  end

  # Values Ruby refused, which is how Claude's filler values show up.
  def refused_count
    results.sum { |result| result["refused"].size }
  end
end
