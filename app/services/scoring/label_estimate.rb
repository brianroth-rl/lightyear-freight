module Scoring
  # Says what labelling should cost, from the best evidence there is.
  class LabelEstimate
    def initialize(model)
      @model = model
    end

    def describe(count)
      average, source = best_guess
      return "an unknown amount, as Claude hasn't been used yet" if average.nil?

      # Never "$0.00", because it isn't free.
      "about #{Report.dollars([average * count, 0.01].max)}, #{source}"
    end

    private

    def best_guess
      [
        [average(label_costs(@model)), "going by earlier labels"],
        [scaled { |model| label_costs(model) }, "a rough guess from another model's labels"],
        [scaled { |model| review_costs(model) }, "a rough guess from earlier reviews"]
      ].find { |cost, _source| cost } || []
    end

    def label_costs(model)
      JobLabel.where(model:).where.not(cost_usd: nil).pluck(:cost_usd) + run_costs(LabelScoreRun, model)
    end

    def review_costs(model)
      Review.where(model:).where.not(cost_usd: nil).pluck(:cost_usd) + run_costs(ScoreRun, model)
    end

    def run_costs(runs, model)
      runs.where(model:).flat_map(&:results).pluck("cost_usd").compact
    end

    # Adjusts another model's cost by the difference in price.
    def scaled
      prices = Rails.configuration.x.claude.prices
      prices.each do |model, price|
        cost = average(yield(model))
        return cost * prices.fetch(@model)[:output] / price[:output] if cost
      end
      nil
    end

    def average(costs)
      costs.sum.to_f / costs.size if costs.any?
    end
  end
end
