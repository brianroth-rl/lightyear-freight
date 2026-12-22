module BookingChat
  # What Claude can look up, and the one thing it can change. Nothing here can create a job.
  class Tools
    MAX_CUSTOMERS = 5
    MAX_PAST_JOBS = 8

    class BadInput < StandardError; end

    def self.tool(name, description, properties = {}, required: properties.keys)
      {
        name:, description:, strict: true,
        input_schema: { type: "object", properties:, required: required.map(&:to_s), additionalProperties: false }
      }
    end

    REPLACE_HAND_SET = {
      type: "boolean", description: "True only if the manager asked in the chat to change a field they set by hand."
    }.freeze

    DEFINITIONS = [
      tool("find_customers", "Finds customers by part of their name or their contact's name. If nothing matches, it lists every customer.",
           { search: { type: "string" } }),
      tool("find_sellers", "Finds sellers by part of their name or of an item they sell, such as \"detonators\". Gives each seller's whole " \
                           "list, with what one of each item weighs. If nothing matches, it lists every seller.",
           { search: { type: "string" } }),
      tool("past_jobs", "A customer's latest jobs: cargo, seller, quantity if known, weight, route, price, and whether each was late.",
           { customer_id: { type: "integer" } }),
      tool("pilots", "Our active pilots, the most available first, with ship, license, the most weight it covers, how many jobs each " \
                     "has in progress, and whether they are flying one of them now. Once the booking has a weight, pilots who can't take " \
                     "it are left out. Once it has an origin and destination, it also says where each pilot would come from and when they " \
                     "could deliver, soonest first."),
      tool("suggest_price", "Our suggested price, based on past jobs. Give a weight, or an item and a quantity. Distance changes the price, so give the origin and " \
                            "destination if you know both.",
           {
             weight_metric_tons: { type: "integer" }, item: { type: "string", description: "Written exactly as it is on the seller's list." },
             quantity: { type: "integer" }, origin: { type: "string" }, destination: { type: "string" }
           }, required: []),
      tool("update_booking",
           "Fills in the booking form, except the price. Send everything you know in one call, and leave out fields you aren't changing. " \
           "Returns the booking, and why any value was refused.",
           {
             customer_id: { type: "integer" }, seller_id: { type: "integer" },
             item: { type: "string", description: "One item from the seller's list, written exactly as it is there." },
             quantity: { type: "integer", description: "How many of the item. The weight is worked out from it, so don't send both." },
             weight_metric_tons: { type: "integer", description: "Only if the manager gave a weight. It replaces the quantity." },
             origin: { type: "string" }, destination: { type: "string" },
             promised_at: { type: "string", description: "YYYY-MM-DD HH:MM in UTC. Use YYYY-MM-DD if no time was given, which means 17:00." },
             pilot_id: { type: "integer" },
             clear: { type: "array", items: { type: "string", enum: UpdateBooking::NAMES.values }, description: "Fields to empty." },
             replace_hand_set: REPLACE_HAND_SET
           }, required: []),
      # Separate from update_booking, where Claude sometimes sent a price of 0 that nobody asked for.
      tool("set_price", "Sets the price to an amount the manager gave you in the chat. The suggested price fills in without this.",
           { price_credits: { type: "integer" }, replace_hand_set: REPLACE_HAND_SET }, required: [:price_credits])
    ].freeze

    # The booking fields that changed, so the page can show them.
    attr_reader :changed_fields

    def initialize(booking)
      @booking = booking
      @changed_fields = []
    end

    # Takes the blocks in which Claude asked for tools, and returns the blocks that answer them.
    def answer(requests)
      requests.map do |request|
        { type: "tool_result", tool_use_id: request["id"], content: run(request["name"], request["input"]).to_json }
      rescue BadInput => e
        { type: "tool_result", tool_use_id: request["id"], content: e.message, is_error: true }
      end
    end

    private

    def run(name, input)
      raise BadInput, "The input wasn't valid JSON." unless input.is_a?(Hash)

      case name
      when "find_customers" then find_customers(input["search"].to_s)
      when "find_sellers" then find_sellers(input["search"].to_s)
      when "past_jobs" then past_jobs(input["customer_id"])
      when "pilots" then pilots
      when "suggest_price" then suggest_price(weight_for(input), *input.values_at("origin", "destination").compact_blank)
      when "update_booking", "set_price" then update_booking(input)
      else raise BadInput, "There is no tool called #{name}."
      end
    end

    def find_customers(search)
      pattern = "%#{Account.sanitize_sql_like(search.squish)}%"
      found = Account.where("name LIKE :pattern OR contact_name LIKE :pattern", pattern:).order(:name).limit(MAX_CUSTOMERS)
      return { matches: [], every_customer: Account.order(:name).pluck(:id, :name).map { |id, name| { id:, name: } } } if found.empty?

      matches = found.map do |customer|
        {
          id: customer.id, name: customer.name, contact: customer.contact_name, home_system: customer.home_system,
          outstanding_balance_credits: customer.amount_owed, past_due_credits: customer.amount_overdue
        }
      end
      { matches: }
    end

    def find_sellers(search)
      sellers = Account.selling.includes(:items).order(:name).to_a
      # Every word has to match, with or without a plural s.
      words = search.downcase.split.map { |word| word.length > 3 ? word.delete_suffix("s") : word }
      found = sellers.select { |seller| words.any? && [nil, *seller.items].any? { |item| matches?("#{seller.name} #{item&.name}", words) } }
      facts = ->(seller) { { id: seller.id, name: seller.name, home_system: seller.home_system, items: seller.items.map { |item| item_facts(item) } } }
      found.any? ? { matches: found.map(&facts) } : { matches: [], every_seller: sellers.map(&facts) }
    end

    def item_facts(item)
      { name: item.name, unit_weight_kg: item.unit_weight_kg&.to_f }.compact
    end

    # The weight Claude gave, or what the items weigh.
    def weight_for(input)
      return input["weight_metric_tons"].to_i if input["weight_metric_tons"]

      quantity = input["quantity"].to_i
      raise BadInput, "Give a weight, or an item and a quantity of at least 1." unless quantity.positive?

      item = Item.where.not(unit_weight_kg: nil).find_by(name: input["item"]) or raise BadInput, "We don't know what that item weighs."
      item.tons_for(quantity)
    end

    def matches?(text, words)
      words.all? { |word| text.downcase.include?(word) }
    end

    def past_jobs(customer_id)
      customer = Account.find_by(id: customer_id) or raise BadInput, "There is no customer with that id."
      customer.jobs.includes(:seller).newest_first.limit(MAX_PAST_JOBS).map do |job|
        {
          reference: job.reference, status: job.status, cargo: job.cargo, seller: job.seller&.name, quantity: job.quantity, weight_metric_tons: job.mass_tonnes,
          origin: job.origin, destination: job.destination, price_credits: job.quoted_price,
          promised_on: job.promised_at.to_date.iso8601, late: job.late?
        }
      end
    end

    # The fewest jobs in progress first, then whoever's last job is due soonest. Claude tends to pick from the top.
    def pilots
      in_progress = Job.where(status: %i[scheduled in_transit]).group(:pilot_id).count
      flying = Job.in_transit.distinct.pluck(:pilot_id)
      last_due = Job.where.not(status: :cancelled).group(:pilot_id).maximum(:promised_at)
      weight = @booking.mass_tonnes.to_i
      available = Pilot.active.select { |pilot| pilot.can_carry?(weight) }.sort_by { |pilot| [in_progress.fetch(pilot.id, 0), last_due[pilot.id].to_i, pilot.name] }
      facts = available.map do |pilot|
        {
          id: pilot.id, name: pilot.name, ship: pilot.ship_name, license: pilot.licence,
          weight_limit_metric_tons: pilot.weight_limit || "none",
          jobs_in_progress: in_progress.fetch(pilot.id, 0), flying_now: flying.include?(pilot.id), **plan_facts(pilot)
        }
      end
      facts.each_with_index.sort_by { |pilot, index| [pilot[:could_deliver_at].to_s, index] }.map(&:first)
    end

    def plan_facts(pilot)
      route = @booking.route or return {}

      spot = PilotPlan.new(pilot).place_job(@booking.origin, @booking.destination, route.travel_hours)
      { comes_from: spot.from, flies_empty_light_years: spot.empty.round(-2), could_deliver_at: spot.done_at.strftime("%Y-%m-%d %H:%M") }
    end

    def suggest_price(weight, *ends)
      raise BadInput, "The weight has to be at least 1." unless weight.positive?

      unknown = ends - Job.systems
      raise BadInput, "We don't serve #{unknown.to_sentence}." if unknown.any?

      distance = StarMap.new.route(*ends)&.distance if ends.size == 2
      suggestion = SuggestedPrice.for(weight, distance:) or raise BadInput, "There are no past jobs to base a price on."
      {
        weight_metric_tons: weight, suggested_credits: suggestion.amount, for_distance_credits: suggestion.distance_part || "not counted", based_on: "the #{suggestion.jobs_count} past jobs closest in weight",
        lowest_credits: suggestion.lowest, highest_credits: suggestion.highest
      }
    end

    def update_booking(input)
      update = UpdateBooking.new(@booking, input)
      result = update.call
      @changed_fields |= update.changed_fields
      result
    end
  end
end
