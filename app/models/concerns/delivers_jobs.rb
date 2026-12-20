# For anything that has jobs.
module DeliversJobs
  extend ActiveSupport::Concern

  # A whole percentage of delivered jobs, or nil if nothing has been delivered yet.
  def on_time_percent
    delivered = jobs.delivered.count
    ((delivered - jobs.delivered.late.count) * 100.0 / delivered).round if delivered.positive?
  end
end
