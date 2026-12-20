module BookingChat
  # Gets Claude's reply to the latest message. Claude can ask for lookups first: we run them, send the
  # results back and ask again, until it answers. The page is updated as it goes.
  class Reply
    include ClaudeApi

    MAX_CALLS = 8
    # How often the page is sent the reply so far, in seconds.
    SHOW_EVERY = 0.1

    def initialize(booking, run)
      @booking = booking
      @run = run
      @page = Page.new(booking)
    end

    def call
      MAX_CALLS.times do
        return unless @booking.chat_run_current?(@run)

        @booking.update!(chat_active_at: Time.current)
        message, duration_ms = ask
        return unless @booking.chat_run_current?(@run)

        return if record(message, duration_ms)
      end
      raise ClaudeCall::Failed, "Claude looked things up #{MAX_CALLS} times without answering."
    rescue ClaudeCall::Failed => e
      stop_with(e.message)
    rescue StandardError
      stop_with("Something went wrong in our own code. The Sidekiq log has the details.")
      raise
    end

    private

    def ask
      started = now
      shown = started
      message = explain_errors do
        stream = claude_client.messages.stream(**Prompt.new(@booking).request)
        stream.each do |event|
          next unless event.type == :text && now - shown > SHOW_EVERY

          @page.show_text(event.snapshot)
          shown = now
        end
        stream.accumulated_message
      end
      [message, ((now - started) * 1000).round]
    end

    # Returns true when Claude has finished. What it said and the results of its lookups are saved
    # together, because a conversation with one and not the other can't be continued.
    def record(message, duration_ms)
      tools = Tools.new(@booking)
      usable = %i[end_turn tool_use].include?(message.stop_reason)
      saved = Booking.transaction do
        said = save(message, duration_ms, usable:)
        requests = usable ? said.blocks("tool_use") : []
        results = @booking.messages.create!(role: :user, content: tools.answer(requests)) if requests.any?
        @booking.update!(chat_status: :idle) if usable && results.nil?
        [said, results].compact
      end
      @page.show_messages(saved, changed_fields: tools.changed_fields)
      explain_stop(message.stop_reason) unless usable
      @booking.chat_idle?
    end

    def save(message, duration_ms, usable:)
      usage = message.usage
      @booking.messages.create!(
        role: :assistant, content: JSON.parse(message.to_json).fetch("content"), usable:, duration_ms:,
        input_tokens: usage.input_tokens, output_tokens: usage.output_tokens,
        cache_write_tokens: usage.cache_creation_input_tokens.to_i, cache_read_tokens: usage.cache_read_input_tokens.to_i,
        cost_usd: cost_of(@booking.chat_setup["model"], usage)
      )
    end

    def explain_stop(reason)
      case reason
      when :refusal then raise ClaudeCall::Failed, "Claude declined to answer."
      when :max_tokens then raise ClaudeCall::Failed, "Claude's answer was cut off before it finished."
      else raise ClaudeCall::Failed, "Claude stopped early (#{reason})."
      end
    end

    def stop_with(error)
      return unless @booking.chat_run_current?(@run)

      @booking.update!(chat_status: :failed, chat_error: error.truncate(255))
      @page.show_status
    end

    def now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
