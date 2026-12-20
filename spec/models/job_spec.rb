require "rails_helper"

RSpec.describe Job do
  subject { build(:job) }

  it { is_expected.to belong_to(:customer) }
  it { is_expected.to belong_to(:pilot) }
  it { is_expected.to validate_uniqueness_of(:reference).case_insensitive }
  it { is_expected.to validate_numericality_of(:quoted_price).only_integer.is_greater_than(0) }

  it "needs a pickup time once it is in transit" do
    expect(build(:job, status: :in_transit, picked_up_at: nil)).not_to be_valid
  end

  it "needs a delivery time once it is delivered" do
    expect(build(:job, :delivered, delivered_at: nil)).not_to be_valid
  end

  it "can't be delivered before it was picked up" do
    job = build(:job, :delivered, picked_up_at: 1.day.ago, delivered_at: 2.days.ago)

    expect(job).not_to be_valid
    expect(job.errors[:delivered_at]).to include("can't be before pickup")
  end

  describe "#late?" do
    let(:promised_at) { Time.zone.local(2026, 12, 1, 18) }

    it "is false when delivered exactly on time" do
      expect(build(:job, :delivered, promised_at:, delivered_at: promised_at)).not_to be_late
    end

    it "is true when delivered a second after the promised time" do
      expect(build(:job, :delivered, promised_at:, delivered_at: promised_at + 1)).to be_late
    end

    it "is true when still in transit past the promised time" do
      travel_to(promised_at + 1.hour) { expect(build(:job, :in_transit, promised_at:)).to be_late }
    end

    it "is false when still in transit before the promised time" do
      travel_to(promised_at - 1.hour) { expect(build(:job, :in_transit, promised_at:)).not_to be_late }
    end

    it "is false for cancelled jobs" do
      expect(build(:job, status: :cancelled, promised_at: 1.year.ago)).not_to be_late
    end
  end

  it "has a late scope that agrees with #late?" do
    promised_at = 1.day.ago
    create(:job, promised_at:)
    create(:job, status: :cancelled, promised_at:)
    create(:job, :in_transit, promised_at:, picked_up_at: 3.days.ago)
    create(:job, :in_transit, promised_at: 1.day.from_now)
    create(:job, :delivered, promised_at:, delivered_at: promised_at)
    create(:job, :delivered, promised_at:, delivered_at: promised_at + 1.hour)

    expect(described_class.late).to match_array(described_class.all.select(&:late?))
    expect(described_class.late.count).to eq(3)
  end
end
