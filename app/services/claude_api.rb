# What every call to Claude needs: a client that never retries by itself, because every attempt can
# cost money, errors in plain English, and the cost.
module ClaudeApi
  TIMEOUT_SECONDS = 180
  # Compared with the normal price for input.
  CACHE_WRITE_RATE = 1.25
  CACHE_READ_RATE = 0.05

  private

  def claude_client
    key = ENV["ANTHROPIC_API_KEY"].presence
    raise ClaudeCall::Failed, "There is no API key. Add ANTHROPIC_API_KEY to .env.development, then run docker compose up -d." unless key

    Anthropic::Client.new(api_key: key, max_retries: 0, timeout: TIMEOUT_SECONDS)
  end

  def explain_errors
    yield
  rescue Anthropic::Errors::AuthenticationError, Anthropic::Errors::PermissionDeniedError
    raise ClaudeCall::Failed, "Claude didn't accept the API key. Check ANTHROPIC_API_KEY in .env.development."
  rescue Anthropic::Errors::RateLimitError
    raise ClaudeCall::Failed, "Too many requests to Claude just now. Wait a minute and try again."
  rescue Anthropic::Errors::APITimeoutError
    raise ClaudeCall::Failed, "Claude took longer than #{TIMEOUT_SECONDS / 60} minutes to answer."
  rescue Anthropic::Errors::APIConnectionError
    raise ClaudeCall::Failed, "Couldn't reach Claude. Check the internet connection."
  rescue Anthropic::Errors::APIStatusError => e
    raise ClaudeCall::Failed, "Claude returned an error (#{e.status}): #{e.api_message || 'no details given'}"
  end

  def cost_of(model, usage)
    price = Rails.configuration.x.claude.prices[model]
    return if price.nil?

    input = usage.input_tokens + (usage.cache_creation_input_tokens.to_i * CACHE_WRITE_RATE) +
            (usage.cache_read_input_tokens.to_i * CACHE_READ_RATE)
    ((input * price[:input]) + (usage.output_tokens * price[:output])) / 1_000_000.0
  end
end
