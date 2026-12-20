require "rails_helper"

RSpec.describe Pricing::Comparison do
  cost_class = Struct.new(:customer_id, :destination, :total, :total_if_billed, :revenue)

  define_method(:costs) do |customer_id, amounts, destination: "Vega", billed: amounts|
    amounts.zip(billed).map { |total, total_if_billed| cost_class.new(customer_id, destination, total, total_if_billed, 1_000) }
  end

  def figures(list, key = 1, by: :customer_id)
    described_class.new(list, by:)[key]
  end

  it "expects the median of other customers' jobs to the same place", :aggregate_failures do
    others = costs(2, [10, 20, 30, 40, 9_000]) + costs(3, [500] * 9, destination: "Deneb")
    result = figures(costs(1, [130, 30]) + others)

    expect(result).to have_attributes(actual: 160, expected: 60, excess: 100, excess_percent: 5.0)
    expect(result.rows.map(&:anywhere)).to all(be(false))
  end

  it "uses jobs to anywhere if fewer than 5 others went there", :aggregate_failures do
    result = figures(costs(1, [100]) + costs(2, [0] * 4) + costs(3, [60] * 7, destination: "Deneb"))

    expect(result.expected).to eq(60)
    expect(result.rows.first.anywhere).to be(true)
  end

  it "compares a destination with everywhere else" do
    list = costs(1, [300] * 3) + costs(2, [40] * 3, destination: "Deneb") + costs(3, [60] * 3, destination: "Altair")

    expect(figures(list, "Vega", by: :destination).expected).to eq(150)
  end

  it "has empty figures for a customer with no jobs" do
    expect(figures(costs(2, [1]), 1)).to have_attributes(size: 0, excess_percent: 0.0, flagged?: false)
  end

  describe "who is flagged" do
    let(:others) { costs(2, [0] * 10) }

    def failed(amounts, **)
      figures(costs(1, amounts, **) + others).checks.reject(&:passed).map(&:name)
    end

    it "needs every rule to pass", :aggregate_failures do
      expect(failed([50] * 10)).to be_empty
      expect(failed([50] * 9)).to eq(%i[enough_jobs])
      expect(failed([49] * 10)).to eq(%i[high_excess not_one_disaster])
      expect(failed(([300] * 3) + ([0] * 7))).to eq(%i[several_costly_jobs])
      expect(failed([9_000, 10, 10, 10] + ([0] * 6))).to eq(%i[not_one_disaster])
    end

    it "says to fix our billing if that would be enough", :aggregate_failures do
      ours = figures(costs(1, [100] * 10, billed: [10] * 10) + others)
      theirs = figures(costs(1, [100] * 10, billed: [73] * 10) + others)

      expect(ours).to have_attributes(flagged?: true, fix_billing?: true, billing_gap: 900)
      expect(theirs).to have_attributes(flagged?: true, fix_billing?: false, suggested_increase: 7.5)
    end
  end
end
