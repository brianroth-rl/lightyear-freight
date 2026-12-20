module Pricing
  # The figures for one customer or destination over one year, and whether they stand out.
  class Figures
    # One job's cost beside what a typical job costs. `anywhere` means too few others went there to compare with.
    Row = Data.define(:cost, :expected, :anywhere) do
      delegate :job, to: :cost

      def excess
        cost.total - expected
      end

      def costly?(if_billed: false)
        (if_billed ? cost.total_if_billed : cost.total) > expected
      end
    end

    Check = Data.define(:name, :value, :passed)

    attr_reader :rows

    def initialize(rows)
      @rows = rows
    end

    delegate :size, to: :rows

    def revenue
      @revenue ||= rows.sum { |row| row.cost.revenue }
    end

    def part(name)
      rows.sum { |row| row.cost.public_send(name) }
    end

    def actual
      rows.sum { |row| row.cost.total }
    end

    def expected
      rows.sum(&:expected)
    end

    def excess
      actual - expected
    end

    # What we could have billed and didn't, as far as it covers the cost.
    def billing_gap
      rows.sum { |row| row.cost.total - row.cost.total_if_billed }
    end

    def by_cause
      rows.each_with_object(Hash.new(0)) { |row, sums| row.cost.by_cause.each { |cause, amount| sums[cause] += amount } }
    end

    def excess_percent(if_billed: false)
      percent(rows, if_billed)
    end

    def costly_rows
      rows.select(&:costly?).sort_by { |row| [-row.excess, row.job.reference] }
    end

    def flagged?(if_billed: false)
      checks(if_billed:).all?(&:passed)
    end

    def fix_billing?
      flagged? && !flagged?(if_billed: true)
    end

    # The rules for being flagged, with how this one measures up.
    def checks(if_billed: false)
      costly = rows.count { |row| row.costly?(if_billed:) }
      overall = percent(rows, if_billed)
      without_one = percent(without_worst(if_billed), if_billed)
      [
        Check.new(name: :enough_jobs, value: size, passed: size >= MINIMUM_JOBS),
        Check.new(name: :high_excess, value: overall, passed: overall >= MINIMUM_EXCESS_PERCENT),
        Check.new(name: :several_costly_jobs, value: costly, passed: costly >= MINIMUM_COSTLY_JOBS),
        Check.new(name: :not_one_disaster, value: without_one, passed: without_one >= MINIMUM_EXCESS_PERCENT)
      ]
    end

    # The price increase that would recover the excess once our billing is right, to the nearest half percent.
    def suggested_increase
      (excess_percent(if_billed: true) * 2).round / 2.0
    end

    private

    def without_worst(if_billed)
      worst = rows.max_by { |row| cost(row, if_billed) }
      rows.reject { |row| row.equal?(worst) }
    end

    def percent(rows, if_billed)
      return 0.0 if rows.empty?

      rows.sum { |row| cost(row, if_billed) - row.expected } * 100.0 / rows.sum { |row| row.cost.revenue }
    end

    def cost(row, if_billed)
      if_billed ? row.cost.total_if_billed : row.cost.total
    end
  end
end
