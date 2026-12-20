require "spec_helper"
ENV["RAILS_ENV"] = "test"
require_relative "../config/environment"
abort("The Rails environment is running in production mode!") if Rails.env.production?
require "rspec/rails"
require_relative "support/claude_helpers"
require_relative "support/true_hidden_cost"

# Never the real key, even when the container has one.
ENV["ANTHROPIC_API_KEY"] = "test-key"

# The layout needs the compiled stylesheet, which Git ignores.
system("bundle", "exec", "rails", "tailwindcss:build", exception: true) unless Rails.root.join("app/assets/builds/tailwind.css").exist?

ActiveRecord::Migration.maintain_test_schema!

RSpec.configure do |config|
  config.include FactoryBot::Syntax::Methods
  config.include ActiveSupport::Testing::TimeHelpers
  config.include ClaudeHelpers
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end
