# Suggests a price from what we charged for loads of about the same weight. Weight explains nearly all
# of the price in our data. docs/BOOKING_SPEC.md says how this was tested.
class SuggestedPrice
  JOBS = 20
  ROUND_TO = 50

  Suggestion = Data.define(:amount, :jobs_count, :lowest, :highest)

  # Returns nil if we have no past jobs to go on.
  def self.for(mass_tonnes)
    prices = Job.where.not(status: :cancelled).where(promised_at: 1.year.ago..Time.current)
                .order(Arel.sql("ABS(mass_tonnes - ?)", mass_tonnes), promised_at: :desc, id: :desc)
                .limit(JOBS).pluck(:quoted_price).sort
    return if prices.empty?

    median = (prices[(prices.size - 1) / 2] + prices[prices.size / 2]) / 2.0
    amount = [(median / ROUND_TO).round * ROUND_TO, ROUND_TO].max
    Suggestion.new(amount:, jobs_count: prices.size, lowest: prices.first, highest: prices.last)
  end
end
