module Scoring
  # Has the sample conversations with Claude, exactly as the page would, and marks the bookings. Each
  # booking is deleted afterwards and none becomes a job.
  class RunBookingScore
    MAX_FAILURES_IN_A_ROW = RunScore::MAX_FAILURES_IN_A_ROW

    class NotReady < StandardError; end

    def initialize(model:)
      @samples = BookingSample.all
      @setup = BookingChat::Prompt.setup.merge("model" => model)
    end

    delegate :size, to: :@samples

    def messages_count
      @samples.sum { |sample| sample.messages.size }
    end

    # Yields each result as it comes in. Saves after every conversation, so stopping halfway keeps
    # whatever has already been paid for.
    def call
      missing = @samples.flat_map(&:missing).uniq
      raise NotReady, "Not in the database: #{missing.to_sentence}. The sample requests need the seeded company." if missing.any?

      run = create_run
      @samples.each do |sample|
        result = converse(sample)
        run.add(result)
        yield result if block_given?
        break if run.results.last(MAX_FAILURES_IN_A_ROW).count { |r| r["outcome"] == "failed" } == MAX_FAILURES_IN_A_ROW
      end
      run
    end

    private

    # Both the instructions and the tools tell Claude what to do, so a change to either is a new version.
    def create_run
      instructions = "#{@setup['system']}\nTools\n\n#{JSON.pretty_generate(@setup['tools'])}"
      BookingScoreRun.create!(
        model: @setup["model"], prompt_version: Digest::SHA256.hexdigest(instructions).first(8), instructions:, planned_count: size
      )
    end

    def converse(sample)
      booking = start(sample)
      marker = BookingMarker.new(sample)
      sample.messages.each do |message|
        break unless booking.say(message) == :sent

        BookingChat::Reply.new(booking, booking.chat_run).call
        booking.reload
        break unless booking.chat_idle?
      end
      result_for(sample, booking, marker)
    ensure
      booking&.destroy!
    end

    def start(sample)
      booking = Booking.new(chat_setup: @setup)
      booking.change_by_hand(sample.set_by_hand)
      booking.save!
      booking
    end

    def result_for(sample, booking, marker)
      calls = booking.messages.assistant.in_order.to_a
      reply = last_reply(booking)
      base = {
        "name" => sample.name, "calls" => calls.size, "cost_usd" => booking.chat_cost.to_f, "refused" => refused(booking), "reply" => reply
      }
      return base.merge("outcome" => "failed", "problems" => [], "error" => booking.chat_error) unless booking.chat_idle?

      base.merge(marker.mark(booking, reply))
    end

    # Everything Claude wrote since the manager's last message.
    def last_reply(booking)
      last_message = booking.messages.typed.maximum(:id)
      booking.messages.assistant.usable.in_order.where(id: last_message..).flat_map { |message| message.blocks("text") }.pluck("text").join("\n\n")
    end

    # What Ruby refused, with the value Claude sent.
    def refused(booking)
      messages = booking.messages.usable.to_a
      inputs = messages.flat_map { |message| message.blocks("tool_use") }.to_h { |block| [block["id"], block["input"]] }
      messages.flat_map { |message| message.blocks("tool_result") }.reject { |block| block["is_error"] }.flat_map do |block|
        answer = JSON.parse(block["content"])
        next [] unless answer.is_a?(Hash)

        answer.fetch("refused", {}).map do |name, reason|
          { "field" => name, "value" => inputs.dig(block["tool_use_id"], input_name(name)).to_s, "reason" => reason }
        end
      end
    end

    def input_name(name)
      BookingChat::UpdateBooking::INPUTS.key(BookingChat::UpdateBooking::NAMES.key(name))
    end
  end
end
