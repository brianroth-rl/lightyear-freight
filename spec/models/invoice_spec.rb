require "rails_helper"

RSpec.describe Invoice do
  subject(:invoice) { build(:invoice) }

  it { is_expected.to validate_uniqueness_of(:number).case_insensitive }

  it "adds up its lines" do
    invoice.save!
    create(:invoice_line, invoice:, amount: 1_200)
    create(:invoice_line, invoice:, charge_type: :docking_wait, amount: 450)

    expect(invoice.reload.total).to eq(1_650)
  end

  describe "#overdue?" do
    it "is false on the due date" do
      expect(build(:invoice, due_on: Date.current)).not_to be_overdue
    end

    it "is true the day after the due date" do
      expect(build(:invoice, due_on: Date.yesterday)).to be_overdue
    end

    it "is false once paid, however late" do
      expect(build(:invoice, due_on: 60.days.ago, paid_on: Date.current)).not_to be_overdue
    end
  end

  it "has an overdue scope that agrees with #overdue?" do
    create(:invoice, due_on: Date.current)
    create(:invoice, due_on: Date.yesterday, paid_on: Date.current)
    overdue = create(:invoice, due_on: Date.yesterday)

    expect(described_class.overdue).to contain_exactly(overdue)
    expect(described_class.all.select(&:overdue?)).to contain_exactly(overdue)
  end
end
