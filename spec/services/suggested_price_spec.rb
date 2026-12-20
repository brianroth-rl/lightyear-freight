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

  it "ignores jobs that are old, canceled or not due yet", :aggregate_failures do
    past(40, 9_000, at: 13.months.ago)
    past(40, 9_000, status: :cancelled)
    past(40, 9_000, at: 2.days.from_now)
    expect(described_class.for(40)).to be_nil

    past(400, 5_000)
    expect(described_class.for(40)).to have_attributes(amount: 5_000, jobs_count: 1)
  end
end
