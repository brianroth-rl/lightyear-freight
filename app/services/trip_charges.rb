# What the star systems charge for one trip, on top of the price: the destination's tariff and docking fee, and a transit fee
# for each system on the way. Goes by the amounts in force on one day.
class TripCharges
  # An amount that is going to be different.
  Change = Data.define(:system, :kind, :amount, :starts_on)

  # stops is the whole route with both ends, or nil if it isn't known.
  def initialize(destination:, stops:, mass:, on: Date.current)
    @destination = destination
    @between = stops ? stops[1..-2] : []
    @mass = mass
    @on = on
  end

  # Credits per metric ton, or nil.
  def tariff_rate
    amount(@destination, "tariff")
  end

  # For the whole load, or nil if there is none or the weight isn't known yet.
  def tariff
    SystemCharge.tariff_for(@mass, tariff_rate) if tariff_rate && @mass
  end

  def docking_fee
    amount(@destination, "docking_fee")&.to_i
  end

  # Pairs of a system and what it charges, in the order the ship passes them.
  def transit_fees
    @transit_fees ||= @between.filter_map { |system| [system, amount(system, "transit_fee").to_i] if amount(system, "transit_fee") }
  end

  def transit_total
    transit_fees.sum(&:last)
  end

  def none?
    key == "none"
  end

  # All of it together, or nil while the tariff can't be worked out.
  def total
    return if tariff_rate && tariff.nil?

    tariff.to_i + docking_fee.to_i + transit_total
  end

  # Changes whenever an amount does, so we can tell whether the manager has seen the latest.
  def key
    parts = { tariff: tariff_rate&.to_s("F"), docking: docking_fee, **transit_fees.to_h }.compact
    parts.any? ? parts.map { |part| part.join(" ") }.join(", ") : "none"
  end

  # What is fixed on the job when it's booked.
  def job_attributes
    { tariff_rate:, tariff_amount: tariff, docking_fee:, transit_fees: transit_fees.presence }
  end

  # The first change to each amount after today, up to the promised day. The job won't pay them.
  def changes(promised_at)
    coming = saved.where(starts_on: @on.tomorrow..promised_at.to_date).order(:starts_on).pluck(*COLUMNS)
    coming.uniq { |system, kind| [system, kind] }.filter_map do |system, kind, amount, starts_on|
      next unless relevant?(system, kind) && (amount.positive? ? amount : nil) != amount(system, kind)

      Change.new(system:, kind:, amount:, starts_on:)
    end
  end

  COLUMNS = ["destinations.name", :kind, :amount, :starts_on].freeze
  private_constant :COLUMNS

  private

  def saved
    SystemCharge.joins(:destination).where(destinations: { name: [@destination, *@between] })
  end

  def relevant?(system, kind)
    kind == "transit_fee" ? @between.include?(system) : system == @destination
  end

  # Nil if the system charges nothing.
  def amount(system, kind)
    # In order of date, so the latest one stays.
    @amounts ||= saved.where(starts_on: ..@on).order(:starts_on).pluck(*COLUMNS).to_h { |name, type, amount, _| [[name, type], amount] }
    found = @amounts[[system, kind]]
    found if found&.positive?
  end
end
