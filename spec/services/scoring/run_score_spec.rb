require "rails_helper"

RSpec.describe Scoring::RunScore do
  def run
    described_class.new(model: "claude-opus-5-5").call
  end

  # Answers each request from the job that was sent.
  def stub_answers
    stub_request(:post, ClaudeHelpers::CLAUDE_URL).to_return do |request|
      job = JSON.parse(JSON.parse(request.body)["messages"].first["content"][/\{.*\}/m])
      body = {
        id: "msg_test", type: "message", role: "assistant", model: "claude-opus-5-5", stop_reason: "end_turn", stop_sequence: nil,
        content: [{ type: "text", text: { findings: yield(job) }.to_json }], usage: { input_tokens: 1_000, output_tokens: 500 }
      }
      { status: 200, body: body.to_json, headers: { "content-type" => "application/json" } }
    end
  end

  def answer(job, charge_type, quantity)
    note = job["notes"].first
    { quote: note["text"], note_id: note["id"], explanation: "Because.", charge_type:, quantity: }
  end

  describe "with the real marked jobs" do
    before { Seeds::Generator.new.call }

    let(:key) { described_class.scenarios.index_by { |scenario| scenario["reference"] } }

    it "gives a perfect Claude full marks", :aggregate_failures do
      stub_answers { |job| key[job["reference"]]["expected"].map { |charge| answer(job, charge["charge_type"], charge["quantity"]) } }
      result = run

      expect(result).to be_complete
      expect([result.count("caught"), result.planted_count]).to eq([20, 20])
      expect([result.count("avoided"), result.trap_count]).to eq([15, 15])
      expect(result.wrongly_flagged_count).to eq(0)
      expect(result.cost_usd).to be_within(0.0001).of(35 * 0.014)
      expect(Review.count + Issue.count).to eq(0)
    end

    it "marks down a Claude that bills everything", :aggregate_failures do
      stub_answers { |job| [answer(job, "redelivery", 1)] }
      result = run
      redeliveries = key.values.count { |scenario| scenario["expected"].any? { |charge| charge["charge_type"] == "redelivery" } }

      expect(result.count("caught")).to eq(redeliveries)
      expect(result.count("missed")).to eq(20 - redeliveries)
      expect(result.count("fooled")).to eq(15)
      expect(result.wrongly_flagged_count).to eq(35 - redeliveries)
    end

    it "never sends the answer key" do
      stub_answers { [] }
      run

      expect(WebMock).not_to(have_requested(:post, ClaudeHelpers::CLAUDE_URL).with do |sent|
        sent.body.match?(/expected|gap_hours|own_fault|under_free_limit|already_billed|grumbling|injected/)
      end)
    end

    it "knows when a marked job has had a note added" do
      expect(described_class.changed_jobs).to be_empty
      create(:note, job: Job.find_by!(reference: "LF-1012"))
      expect(described_class.changed_jobs).to eq(["LF-1012"])
    end
  end

  describe "when things go wrong" do
    let(:scenarios) { Array.new(5) { |i| { "reference" => "LF-900#{i}", "trap" => "own_fault", "notes" => [{}], "expected" => [] } } }

    before do
      allow(described_class).to receive(:scenarios).and_return(scenarios)
      scenarios.each { |scenario| create(:note, job: create(:job, reference: scenario["reference"])) }
    end

    it "gives up after 3 failed calls in a row, and leaves them out of the score", :aggregate_failures do
      stub_claude_error(401, "invalid x-api-key")
      result = run

      expect(WebMock).to have_requested(:post, ClaudeHelpers::CLAUDE_URL).times(3)
      expect(result.count("failed")).to eq(3)
      expect(result.trap_count).to eq(0)
      expect(result).not_to be_complete
    end

    it "keeps the cost of an answer that was cut off" do
      stub_claude(stop_reason: "max_tokens", text: "{")

      expect(run.cost_usd).to be_within(0.0001).of(3 * 0.014)
    end

    it "keeps what was paid for when it is stopped halfway", :aggregate_failures do
      stub_claude
      seen = 0
      expect { described_class.new(model: "claude-opus-5-5").call { raise Interrupt if (seen += 1) == 2 } }.to raise_error(Interrupt)

      expect(ScoreRun.sole.results.size).to eq(2)
    end

    it "sends nothing when a marked job is missing", :aggregate_failures do
      scenarios << { "reference" => "LF-9999", "notes" => [], "expected" => [] }

      expect { run }.to raise_error(described_class::NotReady, /LF-9999/)
      expect(ScoreRun.count).to eq(0)
      expect(WebMock).not_to have_requested(:post, ClaudeHelpers::CLAUDE_URL)
    end
  end
end
