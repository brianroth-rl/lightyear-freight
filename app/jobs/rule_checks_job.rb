# Runs the rules in the background: every hour (config/schedule.yml), when the worker starts, and after
# something changes that the rules look at. They are free and safe to repeat, so a failure can be
# retried. After that, the next hourly run catches up.
#
# The hourly run and the one at startup move the simulation on first, so the rules and the payment reminders see
# everything that has happened by now, and only once.
class RuleChecksJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 3

  def perform(started_by)
    simulated = started_by.in?(%w[schedule startup]) && Simulation.current.run
    PaymentRemindersJob.perform_later if simulated || started_by == "startup"
    # Restarting the worker again and again shouldn't run the rules every time.
    return if started_by == "startup" && !simulated && RuleRun.exists?(created_at: 1.hour.ago..)

    RuleChecks.new.call(started_by:)
  end
end
