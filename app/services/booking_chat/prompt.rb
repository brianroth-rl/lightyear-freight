module BookingChat
  # Builds what we send to Claude. The instructions are in app/prompts/book_job.md.erb.
  class Prompt
    TEMPLATE = Rails.root.join("app/prompts/book_job.md.erb")

    # What stays the same for a whole conversation.
    def self.setup
      { "model" => Rails.configuration.x.claude.model, "system" => TEMPLATE.read, "tools" => Tools::DEFINITIONS.as_json }
    end

    def self.facts(booking)
      pilot = booking.pilot
      {
        customer: account_facts(booking.customer), seller: account_facts(booking.seller), item: booking.cargo, quantity: booking.quantity,
        weight_metric_tons: booking.mass_tonnes,
        origin: booking.origin, destination: booking.destination, promised_at: booking.promised_at&.strftime("%Y-%m-%d %H:%M"),
        pilot: pilot && pilot_facts(booking), price_credits: booking.quoted_price, system_charges: charge_facts(booking),
        suggested_price: price_facts(booking), trip: trip_facts(booking),
        set_by_hand: booking.hand_set.to_a.map { |field| UpdateBooking::NAMES.fetch(field) }
      }
    end

    def self.account_facts(account)
      account && { id: account.id, name: account.name, home_system: account.home_system }
    end

    def self.pilot_facts(booking)
      facts = { id: booking.pilot.id, name: booking.pilot.name }
      booking.too_heavy_for_pilot? ? facts.merge(load_is_over_license_limit_of: booking.pilot.weight_limit) : facts
    end

    # Worked out here, so Claude never has to.
    def self.charge_facts(booking)
      charges = booking.system_charges or return
      changes = booking.promised_at ? charges.changes(booking.promised_at) : []
      return "none" if charges.none? && changes.none?

      {
        tariff_credits_per_metric_ton: charges.tariff_rate&.to_f, tariff_credits: charges.tariff, docking_fee_credits: charges.docking_fee,
        transit_fees: charges.transit_fees.map { |system, credits| { system:, credits: } }.presence, total_charges_credits: charges.total,
        price_with_charges_credits: charges.total && booking.quoted_price && (booking.quoted_price + charges.total),
        changes_before_promised_time: changes.map { |change| change.to_h.merge(amount: change.amount.to_f, starts_on: change.starts_on.iso8601) }.presence
      }.compact
    end

    def self.price_facts(booking)
      suggestion = booking.suggested_price or return

      { credits: suggestion.amount, for_distance_credits: suggestion.distance_part }.compact
    end

    def self.trip_facts(booking)
      route = booking.route or return

      {
        distance_light_years: route.distance.round(-2), stops: route.stops, travel_days: (route.travel_hours / 24.0).round(1),
        earliest_delivery: booking.earliest_delivery(route).strftime("%Y-%m-%d %H:%M"),
        promised_too_soon: booking.promised_too_soon?(route), **pilot_trip_facts(booking.placement(route))
      }
    end

    # How the pilot gets to the origin. Nothing if they have never flown for us, so could be anywhere.
    def self.pilot_trip_facts(spot)
      return {} if spot&.from.nil?

      { pilot_comes_from: spot.from, pilot_flies_empty_light_years: spot.empty.round(-2), pilot_can_pick_up_at: spot.pickup_at.strftime("%Y-%m-%d %H:%M") }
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
