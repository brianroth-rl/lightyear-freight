module BookingsHelper
  # What the price field says about the price and the system charges depends on these too.
  PRICE_DEPENDS_ON = %w[mass_tonnes origin destination promised_at].freeze

  TRIP_DEPENDS_ON = %w[origin destination promised_at pilot_id].freeze

  # Adds the fields whose notes have to be shown again when these change.
  def with_dependent_fields(fields, booking)
    fields |= Booking::FOLLOWERS if fields.intersect?(%w[customer_id seller_id])
    fields |= ["quantity"] if fields.include?("cargo")
    fields |= ["mass_tonnes"] if fields.include?("quantity") && (booking.quantity || fields.include?("mass_tonnes"))
    fields |= ["promised_at"] if fields.intersect?(%w[origin destination pilot_id])
    fields |= ["pilot_id"] if fields.intersect?(%w[origin destination])
    fields |= ["quoted_price"] if fields.intersect?(PRICE_DEPENDS_ON)
    fields.intersect?(%w[cargo mass_tonnes promised_at]) ? fields | ["pilot_id"] : fields
  end

  # Says where the booking would fit in a pilot's plan, for the list of pilots. Nil until both ends are known.
  def pilot_placements(booking)
    route = booking.route(star_map) or return

    ->(pilot) { PilotPlan.new(pilot, star_map:).place_job(booking.origin, booking.destination, route.travel_hours) }
  end

  # What has to be chosen before pilots can be compared, such as "an item and where it goes". Nil once it all has been.
  def needed_for_pilots(booking)
    missing = { "cargo" => "an item", "origin" => "where it starts", "destination" => "where it goes" }.reject { |field, _| booking[field] }
    missing.values.to_sentence if missing.any?
  end

  # Everybody who could be chosen, and whoever already is.
  def booking_pilots(booking)
    in_time = ->(spot) { booking.promised_at.nil? || spot.done_at <= booking.promised_at }
    PilotChoices.new(Pilot.active.or(Pilot.where(id: booking.pilot_id)), weight: booking.mass_tonnes, in_time:, &pilot_placements(booking))
  end

  # The active pilot who can carry the load and would deliver it first, with where it fits in their plan.
  def soonest_pilot(booking)
    placements = pilot_placements(booking) or return
    able = Pilot.active.order(:name).select { |pilot| pilot.can_carry?(booking.mass_tonnes.to_i) }
    able.map { |pilot| [pilot, placements.call(pilot)] }.min_by { |_, spot| spot.done_at }
  end

  # Such as ", with 678 credits added for distance"
  def distance_part_text(part)
    return if part.nil? || part.zero?

    safe_join(part.positive? ? [", with ", credits(part), " added for distance"] : [", with ", credits(-part), " taken off for a shorter trip"])
  end

  # Such as "Force pikes from SoroSuub Corporation for Echo Base, Nevarro → ?"
  def booking_summary(booking)
    "#{booking.cargo ? cargo_text(booking) : 'Item to be decided'} from #{booking.seller&.name || 'a seller to be decided'} for #{booking.customer&.name || 'a customer to be decided'}, " \
      "#{booking.origin || '?'} → #{booking.destination || '?'}"
  end

  # Such as "500 × E-11 blaster rifles", for a booking or a job. Without a quantity it's only the item.
  def cargo_text(record)
    record.quantity ? "#{number_with_delimiter(record.quantity)} × #{record.cargo}" : record.cargo
  end

  # What one weighs, such as "4.5 kg" or "30 metric tons"
  def unit_weight(item)
    kilograms = item.unit_weight_kg or return "Not known"
    tons = kilograms / 1_000
    format = { precision: 3, strip_insignificant_zeros: true, delimiter: "," }
    return "#{number_with_precision(kilograms, **format)} kg" if tons < 1

    "#{number_with_precision(tons, **format)} metric #{'ton'.pluralize(tons)}"
  end

  def heavier_than_ever(booking)
    heaviest = Job.maximum(:mass_tonnes)
    heaviest if heaviest && booking.mass_tonnes.to_i > heaviest
  end
end
