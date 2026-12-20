require "rails_helper"

RSpec.describe Customer do
  subject { build(:customer) }

  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_uniqueness_of(:name).case_insensitive }
  it { is_expected.to validate_presence_of(:home_system) }
  it { is_expected.to validate_numericality_of(:payment_terms_days).only_integer.is_greater_than(0) }

  it "can't be deleted while it has jobs" do
    customer = create(:job).customer

    expect(customer.destroy).to be(false)
  end
end
