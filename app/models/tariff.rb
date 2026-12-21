# What a destination charges on deliveries, as a percentage of the freight price. A rate applies from
# its start date until the next one starts, and a rate of 0 ends the tariff. Once a rate has started
# it can't be changed, because jobs may have been booked with it.
class Tariff < ApplicationRecord
  belongs_to :destination

  validates :rate, numericality: { in: 0..100, message: "must be a number from 0 to 100" }
  validates :starts_on, presence: true
  validates :starts_on, uniqueness: { scope: :destination_id, message: "already has a rate" }, if: :starts_on
  validate :two_decimal_places, if: :rate
  validate :starts_today_or_later, if: -> { starts_on && starts_on_changed? }
  validate :not_started_yet, on: :update
  before_destroy { throw :abort if locked? }

  # The rate a system charges on a day, or nil if it charges none.
  def self.rate_for(system, on: Date.current)
    rate = Destination.find_by(name: system)&.tariff_on(on)&.rate
    rate if rate&.positive?
  end

  # On the freight price only, rounded to the nearest credit, with halves rounded up.
  def self.amount(price, rate)
    (price * rate.to_d / 100).round
  end

  # The first rate that starts after today, up to the promised day, or nil.
  def self.change_before(system, promised_at)
    joins(:destination).where(destinations: { name: system }, starts_on: Date.tomorrow..promised_at.to_date).order(:starts_on).first
  end

  # 7.5% rather than 7.50%.
  def self.format_rate(rate)
    "#{rate.to_d.to_s('F').delete_suffix('.0')}%"
  end

  def self.human_attribute_name(attribute, options = {})
    { "rate" => "Rate", "starts_on" => "Start date" }.fetch(attribute.to_s) { super }
  end

  # Goes by the saved start date, not one that has just been typed in.
  def locked?
    persisted? && starts_on_was <= Date.current
  end

  private

  # The database would round it without saying so.
  def two_decimal_places
    given = rate_before_type_cast.to_s.to_d
    errors.add(:rate, "can have up to 2 decimal places") if given != given.round(2)
  end

  def starts_today_or_later
    errors.add(:starts_on, "can't be in the past") if starts_on < Date.current
  end

  def not_started_yet
    errors.add(:base, "This rate has already started, so it can't be changed") if locked?
  end
end
