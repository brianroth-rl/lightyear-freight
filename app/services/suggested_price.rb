# Suggests a price from what we charged for loads of about the same weight, and then for how far the trip is.
# Weight explains nearly all of the price in our older data. docs/BOOKING_SPEC.md says how that was tested, and
# docs/DISTANCE_SPEC.md explains the distance part.
class SuggestedPrice
  JOBS = 20
  ROUND_TO = 50

  # About our average trip, which costs the same as it did before distance counted.
  AVERAGE_LIGHT_YEARS = 40_000
  LIGHT_YEARS_PER_CREDIT = 100

  # distance_part is nil when we don't know the distance. The lowest and highest are what those jobs really cost.
  Suggestion = Data.define(:amount, :distance_part, :jobs_count, :lowest, :highest)

  # Returns nil if we have no past jobs to go on.
  def self.for(mass_tonnes, distance: nil)
    jobs = Job.where.not(status: :cancelled).where(promised_at: 1.year.ago..Time.current)
              .order(Arel.sql("ABS(mass_tonnes - ?)", mass_tonnes), promised_at: :desc, id: :desc)
              .limit(JOBS).pluck(:quoted_price, :distance_price)
    return if jobs.empty?

    prices = jobs.map(&:first)
    # Without the part that was for their own distance, which would otherwise be counted twice.
    without_distance = jobs.map { |price, distance_price| price - distance_price.to_i }.sort
    distance_part = distance && distance_part(distance)
    amount = median(without_distance) + distance_part.to_i
    Suggestion.new(
      amount: [(amount / ROUND_TO).round * ROUND_TO, ROUND_TO].max, distance_part:,
      jobs_count: jobs.size, lowest: prices.min, highest: prices.max
    )
  end

  # What a trip of this length adds, or takes off if it is shorter than average.
  def self.distance_part(distance)
    ((distance - AVERAGE_LIGHT_YEARS) / LIGHT_YEARS_PER_CREDIT.to_f).round
  end

  def self.median(sorted)
    (sorted[(sorted.size - 1) / 2] + sorted[sorted.size / 2]) / 2.0
  end
  private_class_method :median
end
