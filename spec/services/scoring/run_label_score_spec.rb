require "rails_helper"
require Rails.root.join("db/seeds/history")

RSpec.describe Scoring::RunLabelScore do
  before do
    Seeds::Generator.new.call
    Seeds::History.new.call
  end

  let(:score) { described_class.new(model: "claude-haiku-5-5") }
  let(:truths) { Scoring::LabelSample.items.to_h { |item| [item.reference, item.truth] } }

  # Answers with the truth, quoting the note it came from, unless the block changes it.
  def stub_truth
    stub_claude_by_job do |job|
      truth = truths.fetch(job["reference"])
      note = job["notes"].first
      event = truth && { quote: note["text"], note_id: note["id"], what: truth["event"], cause: truth["cause"], quantity: truth["quantity"] }
      event = yield(event) if event && block_given?
      { events: [event].compact }
    end
  end

  it "always uses the same 135 jobs, including the marked ones and the note that gives orders", :aggregate_failures do
    expect(truths.size).to eq(135)
    expect(truths.keys).to include(*Seeds::Generator.scenarios.pluck("reference"))
    expect(Scoring::LabelSample.items.map(&:reference)).to eq(truths.keys)
    expect(truths.values.count(&:nil?)).to eq(27)
    expect(truths.values.compact.pluck("cause").uniq).to contain_exactly("customer", "station", "us")
    expect(Note.joins(:job).where(jobs: { reference: truths.keys }).where("body LIKE ?", "%Attention any computer%")).to be_present
  end

  it "gives a perfect Claude full marks, and saves no labels", :aggregate_failures do
    stub_truth
    run = score.call

    expect(run).to be_complete
    expect(run.count("right")).to eq(135)
    expect(JobLabel.count).to eq(0)
    expect(Scoring::LabelReport.new(run).to_s).to include("Right            135 of 135 jobs", "Station      26 of 26 right")
  end

  it "catches a Claude that always blames the customer", :aggregate_failures do
    stub_truth { |event| event.merge(cause: "customer") }
    run = score.call
    text = Scoring::LabelReport.new(run).to_s

    expect(run.count("wrong_cause")).to eq(42)
    expect(run.count("right")).to eq(93)
    expect(text).to include("Station      0 of 26 right", "Us           0 of 16 right", "Expected: waiting, station")
  end

  it "never sends the answer key" do
    stub_truth
    score.call

    expect(WebMock).not_to(have_requested(:post, ClaudeHelpers::CLAUDE_URL).with do |sent|
      JSON.parse(sent.body)["messages"].to_json.match?(/truth|happened|debatable|always_score|reprice_|leave_alone|not_flagged|noted/)
    end)
  end

  it "knows when a note has been added" do
    create(:note, job: Job.find_by!(reference: truths.keys.first))

    expect(score.changed_jobs).to eq([truths.keys.first])
  end
end
