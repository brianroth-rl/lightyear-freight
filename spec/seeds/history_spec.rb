require "rails_helper"
require Rails.root.join("db/seeds/history")

RSpec.describe Seeds::History do
  let(:today) { Date.new(2026, 12, 19) }
  let(:history) { described_class.new(today:) }
  let(:added) { Job.where(reference: "LF-0001".."LF-1000") }

  before do
    travel_to(today.in_time_zone.change(hour: 9))
    Seeds::Generator.new(today:).call
  end

  it "makes the same plan every time, without touching the database", :aggregate_failures do
    first = history.plan

    expect(described_class.new(today:).plan).to eq(first)
    expect(Job.count).to eq(185)
  end

  it "adds 1,000 sound jobs and leaves the first 185 alone", :aggregate_failures do
    before = Job.order(:id).map(&:attributes)
    history.call

    expect(added.count).to eq(1_000)
    expect(Job.where.not(id: added).order(:id).map(&:attributes)).to eq(before)
    records = added.includes(:customer, :pilot, :notes, :events, invoice: :lines).to_a
    expect(records).to all(be_valid)
    expect(records.flat_map(&:notes) + records.flat_map(&:events) + records.map(&:invoice) + records.flat_map { |job| job.invoice.lines })
      .to all(be_valid)
    records.each do |job|
      times = job.events.sort_by(&:id).map(&:occurred_at)
      expect(times).to eq(times.sort), job.reference
      expect(times.last).to eq(job.delivered_at), job.reference
    end
    expect(records.map(&:delivered_at).minmax).to match([be_between(2.years.ago, 23.months.ago), be < 1.month.ago])
  end

  it "keeps the home page about today", :aggregate_failures do
    RuleChecks.new.call
    before = Issue.open.order(:job_id, :kind).pluck(:job_id, :kind)
    history.call
    RuleChecks.new.call

    expect(before).not_to be_empty
    expect(Issue.open.order(:job_id, :kind).pluck(:job_id, :kind)).to eq(before)
  end

  it "keeps the answer key out of the database", :aggregate_failures do
    history.call

    expect(Note.where("body REGEXP ?", "%\\{|reprice_|leave_alone|fix_billing|not_flagged")).to be_empty
    expect(Note.where(job: added).count).to be > 700
  end

  describe "the planted patterns" do
    let(:cost) do
      truth = history.plan.to_h { |entry| [entry.job[:reference], entry.truth] }.merge(TrueHiddenCost.marked_truth)
      history.call
      TrueHiddenCost.new(truth, today:)
    end

    it "flags exactly the customers the answer key says", :aggregate_failures do
      planted = described_class.planted
      expect(planted.values.pluck("answer").tally).to eq(
        "reprice_customer" => 6, "leave_alone" => 4, "reprice_destination" => 2, "fix_billing" => 2, "not_flagged" => 7
      )

      Customer.pluck(:name).each do |name|
        answer = planted.dig(name, "answer") || "not_flagged"
        result = cost.for(name)
        expect(result[:flagged]).to eq(answer != "not_flagged"), "#{name}: #{result}"
        expect(result[:flagged_if_billed]).to eq(%w[not_flagged fix_billing].exclude?(answer)), "#{name}: #{result}"
      end
    end

    it "would flag the small and one-off cases if not for the rules about them", :aggregate_failures do
      too_few = described_class.planted.values.select { |customer| customer["why"] == "too_few_jobs" }.pluck("name")

      expect(too_few.map { |name| cost.for(name)[:excess] }).to all(be > 5)
      expect(cost.for("Gravity Returns Ltd")[:excess]).to be > 5
    end
  end
end
