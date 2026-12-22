module BookingChatsHelper
  def chat_cost(booking)
    number_to_currency(booking.chat_cost, precision: 4)
  end

  # What Claude did, from the block in which it asked to do it.
  def lookup_summary(block)
    input = block["input"].is_a?(Hash) ? block["input"] : {}
    case block["name"]
    when "find_customers" then "Searched customers for “#{input['search']}”"
    when "find_sellers" then "Searched sellers and their items for “#{input['search']}”"
    when "past_jobs" then "Looked up past jobs for #{Account.find_by(id: input['customer_id'])&.name || 'a customer'}"
    when "pilots" then "Checked which pilots are available"
    when "suggest_price" then "Looked up a price for #{priced_load(input)}"
    when "update_booking" then "Updated the booking"
    when "set_price" then "Set the price"
    else "Tried something it can't do"
    end
  end

  def priced_load(input)
    return pluralize(input["weight_metric_tons"], "metric ton") if input["weight_metric_tons"]

    "#{number_with_delimiter(input['quantity'])} × #{input['item']}"
  end

  def call_summary(message)
    return "We sent the manager's message" if message.typed
    return "We sent the results of the lookups" if message.user?

    cached = message.cache_read_tokens.to_i
    tokens_in = message.input_tokens.to_i + message.cache_write_tokens.to_i + cached
    [
      message.usable? ? "Claude replied" : "Claude's reply couldn't be used",
      "#{number_with_delimiter(tokens_in)} tokens in (#{number_with_delimiter(cached)} from cache)",
      "#{number_with_delimiter(message.output_tokens)} out", (number_to_currency(message.cost_usd, precision: 4) if message.cost_usd),
      "#{(message.duration_ms.to_i / 1000.0).round(1)} s"
    ].compact.join(", ")
  end
end
