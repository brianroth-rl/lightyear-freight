# The switch and daily spending limit for automatic reviews. There is only ever one, and it starts
# switched off, because automatic reviews spend money without a click.
class AutoReviewSetting < ApplicationRecord
  # What to allow for a review whose cost isn't known yet, or never will be. Reviews have cost
  # about 1 cent, so this errs on the high side.
  ALLOWANCE_USD = BigDecimal("0.02")

  validates :daily_limit_usd, numericality: { in: ALLOWANCE_USD..20, message: "must be from $0.02 to $20" }

  def self.current
    find_by(id: 1) || create_or_find_by!(id: 1)
  end

  def self.human_attribute_name(attribute, options = {})
    attribute.to_s == "daily_limit_usd" ? "Daily limit" : super
  end

  # Automatic reviews started since midnight UTC. Reviews the manager asked for don't count.
  def spent_today
    Review.joins(:auto_review).where(reviews: { created_at: Time.current.beginning_of_day.. })
          .sum(Arel.sql("COALESCE(reviews.cost_usd, #{ALLOWANCE_USD.to_s('F')})")).to_d
  end

  def room_for_another?
    spent_today + ALLOWANCE_USD <= daily_limit_usd
  end
end
