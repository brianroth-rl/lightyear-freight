module BookingsHelper
  # What the price field says about the price and tariff depends on these too.
  PRICE_DEPENDS_ON = %w[mass_tonnes destination promised_at].freeze

  # Adds the fields whose notes have to be shown again when these change.
  def with_dependent_fields(fields)
    fields |= ["destination"] if fields.include?("origin")
    fields |= ["quoted_price"] if fields.intersect?(PRICE_DEPENDS_ON)
    fields
  end

  # Such as "Socks for The Left Sock Foundation, Ryloth → ?"
  def booking_summary(booking)
    "#{booking.cargo || 'Cargo to be decided'} for #{booking.customer&.name || 'a customer to be decided'}, " \
      "#{booking.origin || '?'} → #{booking.destination || '?'}"
  end

  def heavier_than_ever(booking)
    heaviest = Job.maximum(:mass_tonnes)
    heaviest if heaviest && booking.mass_tonnes.to_i > heaviest
  end
end
