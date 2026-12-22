require "rails_helper"

RSpec.describe SuggestedPrice do
  def past(mass, price, at: 1.month.ago, **)
    create(:job, mass_tonnes: mass, quoted_price: price, promised_at: at, **)
  end

  it "takes the median of the jobs closest in weight, rounded to 50", :aggregate_failures do
    stub_const("SuggestedPrice::JOBS", 4)
    [[38, 1_000], [41, 1_210], [40, 1_300], [43, 9_000], [200, 50], [1, 50]].each { |mass, price| past(mass, price) }

    expect(described_class.for(40)).to have_attributes(amount: 1_250, jobs_count: 4, lowest: 1_000, highest: 9_000)
  end

  it "adds credits for a longer trip than average, and takes them off for a shorter one", :aggregate_failures do
    past(40, 1_650)
    expect(described_class.for(40)).to have_attributes(amount: 1_650, distance_part: nil)
    { 11_753 => [1_350, -282], 40_000 => [1_650, 0], 107_846 => [2_350, 678] }.each do |distance, (amount, distance_part)|
      expect(described_class.for(40, distance:)).to have_attributes(amount:, distance_part:)
    end
    past(40, 60)
    Job.where(quoted_price: 1_650).delete_all
    expect(described_class.for(40, distance: 2_000).amount).to eq(50)
  end

  it "doesn't count the distance of past jobs", :aggregate_failures do
    past(40, 2_350, distance_price: 678)
    expect(described_class.for(40)).to have_attributes(amount: 1_650, lowest: 2_350, highest: 2_350)
    expect(described_class.for(40, distance: 107_846).amount).to eq(2_350)
  end

  it "ignores jobs that are old, canceled or not due yet", :aggregate_failures do
    past(40, 9_000, at: 13.months.ago)
    past(40, 9_000, status: :cancelled)
    past(40, 9_000, at: 2.days.from_now)
    expect(described_class.for(40)).to be_nil

    past(400, 5_000)
    expect(described_class.for(40)).to have_attributes(amount: 5_000, jobs_count: 1)
  end
end
