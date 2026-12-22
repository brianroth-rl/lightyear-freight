module BookingChat
  # Puts what Claude learned into the booking, with the same checks as the form. Good values are
  # saved even if others are refused, and Claude is told which and why.
  class UpdateBooking
    # Our field => the name Claude uses
    NAMES = {
      "customer_id" => "customer", "seller_id" => "seller", "cargo" => "item", "quantity" => "quantity", "mass_tonnes" => "weight_metric_tons", "origin" => "origin",
      "destination" => "destination", "promised_at" => "promised_at", "pilot_id" => "pilot", "quoted_price" => "price_credits"
    }.freeze
    INPUTS = NAMES.merge("customer_id" => "customer_id", "seller_id" => "seller_id", "pilot_id" => "pilot_id").invert.freeze
    # The weight comes from the quantity, so a change to either replaces the other.
    LINKED = { "quantity" => "mass_tonnes", "mass_tonnes" => "quantity" }.freeze
    DEFAULT_TIME = "17:00".freeze

    attr_reader :changed_fields

    def initialize(booking, input)
      @booking = booking
      @input = input
      @refused = {}
      @changed_fields = []
    end

    def call
      @booking.with_lock do
        raise Tools::BadInput, "This booking is already #{@booking.status}." unless @booking.open?

        values = allowed(wanted)
        @booking.assign_attributes(values)
        follow_accounts(values.keys)
        refuse_invalid(values.keys)
        save
      end
      { changed: @changed_fields.map { |field| NAMES.fetch(field) }, refused: @refused, booking: Prompt.facts(@booking) }
    end

    private

    def wanted
      values = @input.slice(*INPUTS.keys).compact.transform_keys(INPUTS)
      Array(@input["clear"]).each { |name| values[NAMES.key(name)] = nil if NAMES.value?(name) }
      values["promised_at"] = parse_time(values["promised_at"]) if values["promised_at"]
      values.delete("promised_at") if @refused.key?("promised_at")
      values
    end

    def parse_time(text)
      raise ArgumentError unless text.match?(/\A\d{4}-\d\d-\d\d([ T]\d\d:\d\d)?\z/)

      Time.zone.parse(text.length == 10 ? "#{text} #{DEFAULT_TIME}" : text)
    rescue ArgumentError
      refuse("promised_at", "That isn't a real date written as YYYY-MM-DD HH:MM.")
    end

    # Takes out fields the manager set by hand, unless they asked for the change.
    def allowed(values)
      return values if @input["replace_hand_set"]

      by_hand = @booking.hand_set.to_a
      protected_fields = values.keys.select { |field| by_hand.include?(field) || by_hand.include?(LINKED[field]) }
      protected_fields.each { |field| refuse(field, by_hand_reason(by_hand.include?(field) ? field : LINKED[field])) }
      values.except(*protected_fields)
    end

    def by_hand_reason(field)
      "The manager set #{NAMES.fetch(field)} by hand. Change it only if they ask you to."
    end

    # Undoes the values that don't make sense, until what is left does.
    def refuse_invalid(fields)
      until @booking.valid?
        wrong = fields.select { |field| @booking.errors.include?(field) || @booking.errors.include?(field.delete_suffix("_id")) }
        wrong = fields & @booking.changed if wrong.empty?
        break if wrong.empty?

        message = @booking.errors.full_messages.to_sentence
        wrong.each { |field| refuse(field, message) }
        @booking.restore_attributes(wrong)
        fields -= wrong
        follow_accounts(fields)
      end
    end

    # Starts again from what was saved, because an account that filled something in may just have been refused.
    def follow_accounts(fields)
      @booking.restore_attributes(Booking::FOLLOWERS + LINKED.keys - fields)
      @booking.follow_accounts
      @booking.follow_quantity
    end

    def refuse(field, reason)
      @refused[NAMES.fetch(field)] = reason
      nil
    end

    def save
      changed = @booking.changed & Booking::FIELDS
      # A price only comes from Claude when the manager named it, so it counts as theirs.
      @booking.hand_set = (@booking.hand_set.to_a - changed) | (changed & ["quoted_price"]).select { @booking.quoted_price }
      @booking.hand_set -= @booking.worked_out
      @booking.fill_in_price
      @changed_fields = @booking.changed & Booking::FIELDS
      @booking.save!
    end
  end
end
