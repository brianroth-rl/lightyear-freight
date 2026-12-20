module BookingChat
  # Builds what we send to Claude. The instructions are in app/prompts/book_job.md.erb.
  class Prompt
    TEMPLATE = Rails.root.join("app/prompts/book_job.md.erb")

    # What stays the same for a whole conversation.
    def self.setup
      { "model" => Rails.configuration.x.claude.model, "system" => TEMPLATE.read, "tools" => Tools::DEFINITIONS.as_json }
    end

    def self.facts(booking)
      customer = booking.customer
      pilot = booking.pilot
      {
        customer: customer && { id: customer.id, name: customer.name }, cargo: booking.cargo, weight_metric_tons: booking.mass_tonnes,
        origin: booking.origin, destination: booking.destination, promised_at: booking.promised_at&.strftime("%Y-%m-%d %H:%M"),
        pilot: pilot && { id: pilot.id, name: pilot.name }, price_credits: booking.quoted_price,
        set_by_hand: booking.hand_set.to_a.map { |field| UpdateBooking::NAMES.fetch(field) }
      }
    end

    def initialize(booking)
      @booking = booking
    end

    # What the manager typed, after the things that change. Earlier messages are never edited.
    def message(text)
      context = {
        now: Time.current.strftime("%A %-d %B %Y, %H:%M UTC"), systems_we_serve: Job.systems, booking: self.class.facts(@booking)
      }
      [{ type: "text", text: "<context>\n#{JSON.pretty_generate(context)}\n</context>" }, { type: "text", text: }]
    end

    def request
      setup = @booking.chat_setup.deep_symbolize_keys
      {
        model: setup[:model],
        max_tokens: 8_000,
        # Asks for a readable summary of Claude's reasoning, to show behind the scenes.
        thinking: { type: "adaptive", display: "summarized" },
        output_config: { effort: "medium" },
        # Claude rereads the whole chat every time. This makes the part it has already read much cheaper.
        cache_control: { type: "ephemeral" },
        system_: setup[:system],
        tools: setup[:tools],
        messages: @booking.messages.usable.in_order.map { |message| { role: message.role, content: message.content.map(&:deep_symbolize_keys) } }
      }
    end
  end
end
