module UnbilledCharges
  # Makes one request to Claude. Never retries by itself, because every attempt can cost money.
  class ClaudeCall
    class Failed < StandardError; end

    Result = Data.define(:answer, :response, :input_tokens, :output_tokens, :cost_usd)

    MAX_TOKENS = 16_000
    TIMEOUT_SECONDS = 180

    def initialize(prompt, model:)
      @prompt = prompt
      @model = model
    end

    def request
      {
        model: @model,
        max_tokens: MAX_TOKENS,
        # Asks for a readable summary of Claude's reasoning, to show behind the scenes.
        thinking: { type: "adaptive", display: "summarized" },
        output_config: { effort: "medium", format: Answer },
        system_: @prompt.instructions,
        messages: [{ role: "user", content: @prompt.job_details }]
      }
    end

    # The same request in the form it is sent, for showing behind the scenes.
    def request_as_sent
      settings = request
      format = { type: "json_schema", schema: Answer.to_json_schema }
      settings.except(:system_).merge(system: settings[:system_], output_config: settings[:output_config].merge(format:))
    end

    # Yields the raw response as soon as it arrives, so it is kept even if the answer is unusable.
    def call
      message = client.messages.create(**request)
      result = build_result(message)
      yield result if block_given?
      check_finished(message)
      result
    rescue Anthropic::Errors::AuthenticationError, Anthropic::Errors::PermissionDeniedError
      raise Failed, "Claude didn't accept the API key. Check ANTHROPIC_API_KEY in .env.development."
    rescue Anthropic::Errors::RateLimitError
      raise Failed, "Too many requests to Claude just now. Wait a minute and try again."
    rescue Anthropic::Errors::APITimeoutError
      raise Failed, "Claude took longer than #{TIMEOUT_SECONDS / 60} minutes to answer."
    rescue Anthropic::Errors::APIConnectionError
      raise Failed, "Couldn't reach Claude. Check the internet connection."
    rescue Anthropic::Errors::APIStatusError => e
      raise Failed, "Claude returned an error (#{e.status}): #{e.api_message || 'no details given'}"
    end

    private

    def client
      key = ENV["ANTHROPIC_API_KEY"].presence
      raise Failed, "There is no API key. Add ANTHROPIC_API_KEY to .env.development, then run docker compose up -d." unless key

      Anthropic::Client.new(api_key: key, max_retries: 0, timeout: TIMEOUT_SECONDS)
    end

    def build_result(message)
      usage = message.usage
      Result.new(
        answer: (message.parsed_output if message.stop_reason == :end_turn),
        response: JSON.parse(message.to_json),
        input_tokens: usage.input_tokens,
        output_tokens: usage.output_tokens,
        cost_usd: cost(usage)
      )
    end

    def check_finished(message)
      case message.stop_reason
      when :end_turn then nil
      when :refusal then raise Failed, "Claude declined to answer."
      when :max_tokens then raise Failed, "Claude's answer was cut off before it finished."
      else raise Failed, "Claude stopped early (#{message.stop_reason})."
      end
    end

    def cost(usage)
      price = Rails.configuration.x.claude.prices[@model]
      return if price.nil?

      ((usage.input_tokens * price[:input]) + (usage.output_tokens * price[:output])) / 1_000_000.0
    end
  end
end
