module BookingsHelper
  # What the price field says about the price and tariff depends on these too.
  PRICE_DEPENDS_ON = %w[mass_tonnes origin destination promised_at].freeze

  TRIP_DEPENDS_ON = %w[origin destination promised_at].freeze

  # Adds the fields whose notes have to be shown again when these change.
  def with_dependent_fields(fields)
    fields |= Booking::FOLLOWERS if fields.intersect?(%w[customer_id seller_id])
    fields |= ["promised_at"] if fields.intersect?(%w[origin destination])
    fields |= ["quoted_price"] if fields.intersect?(PRICE_DEPENDS_ON)
    fields.include?("mass_tonnes") ? fields | ["pilot_id"] : fields
  end

  # Such as ", with 678 credits added for distance"
  def distance_part_text(part)
    return if part.nil? || part.zero?

    safe_join(part.positive? ? [", with ", credits(part), " added for distance"] : [", with ", credits(-part), " taken off for a shorter trip"])
  end

  # Such as "Force pikes from SoroSuub Corporation for Echo Base, Nevarro → ?"
  def booking_summary(booking)
    "#{booking.cargo || 'Item to be decided'} from #{booking.seller&.name || 'a seller to be decided'} for #{booking.customer&.name || 'a customer to be decided'}, " \
      "#{booking.origin || '?'} → #{booking.destination || '?'}"
  end

  def heavier_than_ever(booking)
    heaviest = Job.maximum(:mass_tonnes)
    heaviest if heaviest && booking.mass_tonnes.to_i > heaviest
  end
end
