module BookingsHelper
  # What the price field says about the price and tariff depends on these too.
  PRICE_DEPENDS_ON = %w[mass_tonnes destination promised_at].freeze

  def with_price_field(fields)
    fields.intersect?(PRICE_DEPENDS_ON) ? fields | ["quoted_price"] : fields
  end

  # Such as "Socks for The Left Sock Foundation, Ryloth → ?"
  def booking_summary(booking)
    "#{booking.cargo || 'Cargo to be decided'} for #{booking.customer&.name || 'a customer to be decided'}, " \
      "#{booking.origin || '?'} → #{booking.destination || '?'}"
  end

  # Active pilots, with what helps to choose between them. Includes the one already chosen.
  def pilot_choices(booking)
    flying = Job.where(status: %i[scheduled in_transit]).group(:pilot_id).count
    Pilot.active.or(Pilot.where(id: booking.pilot_id)).order(:name).map do |pilot|
      ["#{pilot.name}: #{[pilot.licence, "#{pluralize(flying.fetch(pilot.id, 0), 'job')} in progress"].compact_blank.join(', ')}", pilot.id]
    end
  end

  def heavier_than_ever(booking)
    heaviest = Job.maximum(:mass_tonnes)
    heaviest if heaviest && booking.mass_tonnes.to_i > heaviest
  end
end
