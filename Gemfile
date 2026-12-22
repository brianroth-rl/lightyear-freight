source "https://rubygems.org"

ruby "3.3.11"

gem "rails", "~> 8.1.4"

gem "mysql2", "~> 0.5.5"
gem "puma", "~> 8.2"

# The official Claude API client
gem "anthropic", "~> 2.23"

# Background jobs
gem "redis", "~> 5.3.0"
gem "sidekiq", "~> 8.1.8"
gem "sidekiq-cron", "~> 2.4" # Runs jobs on a schedule

# Styling, served by Rails with no CDN and no Node
gem "propshaft"
gem "tailwindcss-rails", "~> 4.7"

# Live pages, with its JavaScript served by Rails
gem "turbo-rails", "~> 2.0"

gem "kaminari"

# Filtering and sorting in tables
gem "ransack", "~> 6.1"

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
  gem "rspec-rails", "~> 8.1"
end
