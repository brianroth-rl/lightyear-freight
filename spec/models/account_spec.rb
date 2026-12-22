require "rails_helper"

RSpec.describe Account do
  subject { build(:account) }

  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_uniqueness_of(:name).case_insensitive }
  it { is_expected.to validate_presence_of(:home_system) }
  it { is_expected.to validate_numericality_of(:payment_terms_days).only_integer.is_greater_than(0) }

  it "sells once it has items, each on the list only once", :aggregate_failures do
    account = create(:account)
    expect(account).not_to be_sells
    create(:item, account:, name: " E-11  blaster rifles ")
    expect(account.reload.items.map(&:name)).to eq(["E-11 blaster rifles"])
    expect(account).to be_sells
    expect(described_class.selling).to eq([account])
    expect(build(:item, account:, name: "E-11 blaster rifles")).not_to be_valid
    expect(build(:item, name: "E-11 blaster rifles")).to be_valid
  end

  it "can't be deleted while it has jobs" do
    customer = create(:job).customer

    expect(customer.destroy).to be(false)
  end
end
