# Runs the rules in the background: every hour (config/schedule.yml), when the worker starts, and after
# something changes that the rules look at. They are free and safe to repeat, so a failure can be
# retried. After that, the next hourly run catches up.
class RuleChecksJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 3

  def perform(started_by)
    # Restarting the worker again and again shouldn't run the rules every time.
    return if started_by == "startup" && RuleRun.exists?(created_at: 1.hour.ago..)

    RuleChecks.new.call(started_by:)
  end
end
