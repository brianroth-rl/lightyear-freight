# A job that is being put together. It can be saved half finished, and becomes a job when it's booked.
class Booking < ApplicationRecord
  include HasChat

  FIELDS = %w[customer_id seller_id cargo quantity mass_tonnes origin destination promised_at pilot_id quoted_price].freeze
  NAMES = { "cargo" => "Item", "mass_tonnes" => "Weight", "quoted_price" => "Price", "promised_at" => "Promised time" }.freeze

  # Where a job starts and ends, until somebody chooses otherwise.
  HOMES = { "origin" => "seller", "destination" => "customer" }.freeze
  # What an account can fill in or clear.
  FOLLOWERS = [*HOMES.keys, "cargo"].freeze

  MAX_TONS = 100_000

  belongs_to :customer, class_name: "Account", optional: true
  belongs_to :seller, class_name: "Account", optional: true
  belongs_to :pilot, optional: true
  belongs_to :job, optional: true

  enum :status, { open: 0, booked: 1, discarded: 2 }

  # The fields the manager filled in. Claude leaves these alone unless it's asked to change them.
  attribute :hand_set, :json, default: -> { [] }

  normalizes :cargo, :origin, :destination, with: ->(text) { text.squish.presence }

  scope :untouched, -> { where(FIELDS.index_with(nil)).where.missing(:messages) }
  scope :started, -> { where.not(id: untouched.select(:id)) }

  # Whatever is filled in has to make sense, even in a booking saved for later.
  validates :cargo, length: { maximum: 255 }
  validates :quantity, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 100_000_000 }, allow_nil: true
  # A weight worked out from the quantity can only be wrong because the quantity is.
  validates :mass_tonnes, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_TONS }, allow_nil: true, unless: :quantity
  validate :quantity_can_be_shipped
  validates :quoted_price, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 10_000_000 }, allow_nil: true
  validates :customer, presence: true, unless: -> { customer_id.nil? }
  validates :seller, presence: true, unless: -> { seller_id.nil? }
  validate :seller_can_sell_it
  validates :pilot, presence: true, unless: -> { pilot_id.nil? }
  validates :origin, :destination, inclusion: { in: ->(_) { Job.systems }, message: "isn't a system we serve" }, allow_nil: true
  validate :goes_somewhere
  # Time passes and pilots go on leave, so these are checked again when the job is booked.
  validate :promised_in_the_future, if: -> { promised_at && (promised_at_changed? || validation_context == :book) }
  # Only when booking, so the weight and the pilot can be changed in either order. Until then the form warns.
  validate :pilot_can_carry_it, on: :book
  # The same goes for the promised time and the trip.
  validate :trip_can_be_made_in_time, on: :book
  validate :pilot_is_active, if: -> { pilot && (pilot_id_changed? || validation_context == :book) }

  validates :customer, :seller, :pilot, :cargo, :mass_tonnes, :origin, :destination, :promised_at, :quoted_price, presence: true, on: :book

  # Error messages start with these names, which match the form.
  def self.human_attribute_name(attribute, options = {})
    NAMES[attribute.to_s] || super
  end

  # Remembers which fields the manager changed. Returns true if the price now has a new suggestion in it.
  def change_by_hand(values)
    assign_attributes(values)
    edited = changed & FIELDS
    follow_accounts
    follow_quantity
    self.hand_set = ((hand_set.to_a | edited) - worked_out).select { |field| self[field].present? }
    fill_in_price
  end

  # Fills in the origin and destination from where the two accounts are, and clears an item the seller doesn't have.
  # It never replaces anything that was chosen, only what an account filled in before.
  def follow_accounts
    return unless customer_id_changed? || seller_id_changed?

    # Emptied first, so that neither end is compared with where the other used to be.
    places = HOMES.select { |place, role| follows?(place, role) }
    places.each_key { |place| self[place] = nil }
    places.each { |place, role| self[place] = home_of(role, place == "origin" ? destination : origin) }
    self.cargo = nil if seller_id_changed? && !cargo_changed? && !on_sellers_list?
  end

  # Works out the weight from the quantity. A weight that somebody gives instead replaces the quantity, so the two always agree.
  def follow_quantity
    return unless quantity_changed? || mass_tonnes_changed? || cargo_changed?

    if mass_tonnes_changed? && mass_tonnes && !quantity_changed?
      self.quantity = nil
    elsif quantity
      self.mass_tonnes = item&.tons_for(quantity)
    elsif quantity_changed? && !mass_tonnes_changed?
      self.mass_tonnes = nil
    end
  end

  # The fields that nobody set, because they come from another one.
  def worked_out
    quantity ? ["mass_tonnes"] : []
  end

  # The item on the seller's list, which knows what one weighs.
  def item
    seller.items.find_by(name: cargo) if seller && cargo
  end

  # The system both accounts are in, if they share one. Then one end has to be chosen.
  def shared_home
    customer.home_system if customer && seller && customer.home_system == seller.home_system
  end

  # Keeps the price in step with the weight and the trip, until somebody sets a price.
  def fill_in_price
    return false if hand_set.to_a.include?("quoted_price")
    return false unless quoted_price.nil? || mass_tonnes_changed? || origin_changed? || destination_changed?

    before = quoted_price
    self.quoted_price = suggested_price&.amount
    quoted_price.present? && quoted_price != before
  end

  # Creates the job, with the tariff fixed at today's rate, and the trip by today's lanes. Returns :booked, :invalid, :closed or
  # :tariff_changed. seen_tariff is the tariff_key the manager saw, so a rate that changed in the
  # meantime is never booked unseen. The lock stops a double click from booking two jobs.
  def book(seen_tariff: tariff_key)
    transaction do
      next :closed unless self.class.lock.find(id).open?

      # So two bookings can't take the same place in the pilot's plan.
      Pilot.lock.find_by(id: pilot_id)
      next :invalid unless valid?(:book)
      next :tariff_changed if seen_tariff != tariff_key

      rate = tariff_rate
      way = route
      spot = PilotPlan.new(pilot).place_job(origin, destination, way&.travel_hours)
      spot.save_following
      job = Job.create!(
        reference: Job.next_reference, customer:, seller:, pilot:, cargo:, quantity:, mass_tonnes:, origin:, destination:, promised_at:, quoted_price:,
        tariff_rate: rate, tariff_amount: rate && SystemCharge.tariff_for(mass_tonnes, rate),
        distance_light_years: way&.distance, route_stops: way&.stops, travel_hours: way&.travel_hours,
        planned_pickup_at: spot.pickup_at, pilot_assigned_at: Time.current, distance_price: way && SuggestedPrice.distance_part(way.distance)
      )
      update!(job:, status: :booked)
      :booked
    end
  end

  # The shortest way there by lane, or nil.
  def route(star_map = StarMap.new)
    star_map.route(origin, destination) if origin && destination
  end

  # The earliest time to promise, or nil. It leaves at least half an hour to finish the booking, and is on the hour.
  # Once there is a pilot it allows for their other jobs, and for getting to the origin.
  def earliest_delivery(way = route)
    return if way.nil?

    ready = done_at(way) + 30.minutes
    ready == ready.beginning_of_hour ? ready : ready.beginning_of_hour + 1.hour
  end

  # Where the job fits in the pilot's plan, or nil until the pilot and both ends are known.
  def placement(way = route)
    PilotPlan.new(pilot).place_job(origin, destination, way.travel_hours) if pilot && way
  end

  # Whether the trip can't be made in time, even if the job were picked up as soon as possible.
  def promised_too_soon?(way = route)
    way.present? && promised_at.present? && promised_at < done_at(way)
  end

  def too_heavy_for_pilot?
    pilot.present? && mass_tonnes.present? && !pilot.can_carry?(mass_tonnes)
  end

  # What the destination charges for each metric ton today, or nil.
  def tariff_rate
    SystemCharge.amount_for(destination, :tariff) if destination
  end

  def tariff_amount
    rate = tariff_rate
    SystemCharge.tariff_for(mass_tonnes, rate) if rate && mass_tonnes
  end

  # A different rate coming in after today but before the promised time. The job won't pay it.
  def tariff_change
    change = SystemCharge.change_before(destination, :tariff, promised_at) if destination && promised_at
    change if change && (change.amount.positive? ? change.amount : nil) != tariff_rate
  end

  # What the form tells the manager about the tariff, to compare when they book.
  def tariff_key
    tariff_rate&.to_s("F") || "none"
  end

  def suggested_price
    SuggestedPrice.for(mass_tonnes, distance: route&.distance) if mass_tonnes.to_i.positive?
  end

  private

  def done_at(way)
    placement(way)&.done_at || way.travel_hours.hours.from_now
  end

  def follows?(place, role)
    return false if attribute_changed?(place) || hand_set.to_a.include?(place)
    return true if self[place].nil?

    attribute_changed?("#{role}_id") && self[place] == Account.find_by(id: attribute_was("#{role}_id"))&.home_system
  end

  # Stays empty if the job would start and end in the same place.
  def home_of(role, other_end)
    account = public_send(role)
    return if account.nil?

    home = account.home_system
    home if Job.systems.include?(home) && home != other_end
  end

  def on_sellers_list?
    seller.present? && seller.items.pluck(:name).include?(cargo)
  end

  def seller_can_sell_it
    booking = validation_context == :book
    if seller && (seller_id_changed? || customer_id_changed? || booking)
      errors.add(:seller, "can't also be the customer") if seller_id == customer_id
      return errors.add(:seller, "has nothing to sell") unless seller.sells?
    end
    return if cargo.nil? || on_sellers_list? || !(cargo_changed? || booking)
    return errors.add(:cargo, "can't be chosen before the seller") if seller.nil?

    errors.add(:cargo, "isn't on #{seller.name}'s list, which has #{seller.items.map(&:name).to_sentence}")
  end

  def quantity_can_be_shipped
    return unless quantity && mass_tonnes && mass_tonnes > MAX_TONS

    errors.add(:quantity, "is too many. Together they weigh more than #{MAX_TONS.to_fs(:delimited)} metric tons")
  end

  def goes_somewhere
    errors.add(:destination, "has to be different from the origin") if origin.present? && origin == destination
  end

  def promised_in_the_future
    errors.add(:promised_at, "has to be in the future") unless promised_at.future?
  end

  def trip_can_be_made_in_time
    way = route
    return unless promised_too_soon?(way) && promised_at.future?

    spot = placement(way)
    getting_there = " and #{pilot.name} can't pick it up before #{spot.pickup_at.strftime('%-d %b %Y, %H:%M')}" if spot && spot.pickup_at > 1.hour.from_now
    errors.add(:promised_at, "has to be #{earliest_delivery(way).strftime('%-d %b %Y, %H:%M')} or later, " \
                             "because the trip takes about #{StarMap.days(way.travel_hours)}#{getting_there}")
  end

  def pilot_can_carry_it
    return unless too_heavy_for_pilot?

    errors.add(:pilot, "can't carry #{mass_tonnes} metric tons. #{pilot.name}'s license covers up to #{pilot.weight_limit}")
  end

  def pilot_is_active
    errors.add(:pilot, "is #{pilot.status.humanize(capitalize: false)}") unless pilot.active?
  end
end
