# What a star system charges, which the customer pays on top of the price. An amount applies from its start date until the
# next one of the same kind starts, and 0 ends it. Once it has started it can't be changed, because jobs may have been
# booked with it.
class SystemCharge < ApplicationRecord
  belongs_to :destination

  # The tariff is in credits per metric ton delivered there. The others are fixed: for each delivery, and for each job that
  # passes through.
  enum :kind, { tariff: 0, docking_fee: 1, transit_fee: 2 }, validate: true

  MOST = { "tariff" => 100 }.freeze
  MOST_FOR_FEES = 10_000

  validate :amount_makes_sense
  validates :starts_on, presence: true
  validates :starts_on, uniqueness: { scope: %i[destination_id kind], message: "already has an amount for this charge" }, if: :starts_on
  validate :starts_today_or_later, if: -> { starts_on && starts_on_changed? }
  validate :not_started_yet, on: :update
  before_destroy { throw :abort if locked? }

  # What a system charges on a day, or nil if it charges nothing.
  def self.amount_for(system, kind, on: Date.current)
    amount = Destination.find_by(name: system)&.charge_on(kind, on)&.amount
    amount if amount&.positive?
  end

  # For the whole load, rounded to the nearest credit, with halves rounded up.
  def self.tariff_for(mass, rate)
    (mass * rate.to_d).round
  end

  # The first amount that starts after today, up to the promised day, or nil.
  def self.change_before(system, kind, promised_at)
    where(kind:).joins(:destination).where(destinations: { name: system }, starts_on: Date.tomorrow..promised_at.to_date).order(:starts_on).first
  end

  # 7.5 rather than 7.50, and 3 rather than 3.0.
  def self.plain(amount)
    amount = amount.to_d
    amount.frac.zero? ? amount.to_i : amount
  end

  # Such as "7.5 credits per metric ton"
  def self.tariff_text(rate)
    "#{plain(rate).to_fs} #{'credit'.pluralize(plain(rate))} per metric ton"
  end

  def self.human_attribute_name(attribute, options = {})
    { "amount" => "Amount", "starts_on" => "Start date", "kind" => "Charge" }.fetch(attribute.to_s) { super }
  end

  # Goes by the saved start date, not one that has just been typed in.
  def locked?
    persisted? && starts_on_was <= Date.current
  end

  private

  def amount_makes_sense
    most = MOST.fetch(kind, MOST_FOR_FEES)
    given = BigDecimal(amount_before_type_cast.to_s, exception: false)
    return errors.add(:amount, "must be a number from 0 to #{most.to_fs(:delimited)}") unless given&.between?(0, most)

    # The database would round it without saying so.
    places = tariff? ? 2 : 0
    return if given == given.round(places)

    errors.add(:amount, tariff? ? "can have up to 2 decimal places" : "has to be in whole credits")
  end

  def starts_today_or_later
    errors.add(:starts_on, "can't be in the past") if starts_on < Date.current
  end

  def not_started_yet
    errors.add(:base, "This amount has already started, so it can't be changed") if locked?
  end
end
