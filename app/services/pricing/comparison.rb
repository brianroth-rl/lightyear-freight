module Pricing
  # Compares each customer's jobs with other customers' jobs to the same place, or each destination's
  # with jobs to everywhere else.
  class Comparison
    # by is :customer_id or :destination.
    def initialize(costs, by:)
      @costs = costs
      @groups = costs.group_by(&by)
      @by = by
      @typical = {}
    end

    # Customer id or destination => Figures
    def all
      @groups.keys.index_with { |key| self[key] }
    end

    def [](key)
      Figures.new(@groups.fetch(key, []).map do |cost|
        amount, anywhere = typical(key, cost.destination)
        Figures::Row.new(cost:, expected: amount, anywhere:)
      end)
    end

    private

    def typical(key, destination)
      @typical[[key, destination]] ||= begin
        others = @costs.reject { |cost| cost.public_send(@by) == key }
        there = others.select { |cost| cost.destination == destination }
        anywhere = there.size < MINIMUM_PEERS
        [median((anywhere ? others : there).map(&:total)), anywhere]
      end
    end

    # Not the average, which a few problem customers would raise so far that they hid each other.
    def median(amounts)
      return 0 if amounts.empty?

      sorted = amounts.sort
      (sorted[(sorted.size - 1) / 2] + sorted[sorted.size / 2]) / 2.0
    end
  end
end
