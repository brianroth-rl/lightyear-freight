redis_config = { url: "redis://#{ENV.fetch('REDIS_HOST', 'redis')}:#{ENV.fetch('REDIS_PORT', 6379)}/0" }

Sidekiq.configure_server do |config|
  config.redis = redis_config
  # sidekiq-cron loads config/schedule.yml by itself. This catches up on what was missed while the worker was stopped.
  config.on(:startup) do
    RuleChecksJob.perform_later("startup")
    PaymentRemindersJob.perform_later
  end
end
Sidekiq.configure_client { |config| config.redis = redis_config }
