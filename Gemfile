source "https://rubygems.org"

ruby "3.3.11"

gem "json", "~> 2.0" # Rails 7.1 can't generate JSON with json 3
gem "rails", "~> 7.1.6"

gem "mysql2", "~> 0.5.5"
gem "puma", "~> 6.4"

# The official Claude API client
gem "anthropic", "~> 2.23"

# Background jobs. Sidekiq 6.5 needs the older connection_pool.
gem "connection_pool", "~> 2.4"
gem "redis", "~> 5.3.0"
gem "sidekiq", "~> 6.5.2"
gem "sidekiq-cron", "~> 1.9.1" # Runs jobs on a schedule

# Styling, served by Rails with no CDN and no Node
gem "propshaft"
gem "tailwindcss-rails", "~> 4.7"

# Live pages, with its JavaScript served by Rails
gem "turbo-rails", "~> 2.0"

gem "kaminari"

# Filtering and sorting in tables
gem "ransack", "~> 4.3.0"

group :development do
  gem "rubocop", require: false
  gem "rubocop-performance", require: false
  gem "rubocop-rails", require: false
  gem "web-console"
end

group :test do
  gem "rails-controller-testing"
  gem "shoulda-matchers"
  gem "webmock"
end

group :development, :test do
  gem "debug", platforms: %i[mri windows]
  gem "factory_bot_rails"
  gem "rspec-rails", "~> 6.1"
end
