require "rails_helper"

RSpec.describe UnbilledCharges::RunReview do
  subject(:run) { described_class.new(review).call }

  let(:job) { create(:job, :delivered) }
  let(:review) { create(:review, job:) }
  let!(:note) { create(:note, job:, body: "Nine hours waiting for a bay.\nThe dockmaster said “soon”.") }

  describe "a good answer" do
    it "opens an issue with the amount worked out by Ruby", :aggregate_failures do
      stub_claude(finding(note, quote: "Nine hours waiting for a bay."))
      run

      expect(job.issues.sole).to have_attributes(
        kind: "unbilled_charge", charge_type: "docking_wait", amount: 1_050, status: "open", review:,
        evidence: "“Nine hours waiting for a bay.”", calculation: "9 hours, less 2 free, is 7 × 150 cr"
      )
      expect(review).to be_succeeded
    end

    it "keeps everything for the behind-the-scenes panel", :aggregate_failures do
      stub_claude(finding(note))
      run

      expect(review.reload).to have_attributes(
        prompt_version: UnbilledCharges::Prompt.version, input_tokens: 1_000, output_tokens: 500, cost_usd: 0.014
      )
      expect(review.request["messages"].first["content"]).to include("Nine hours waiting")
      expect(review.request.dig("output_config", "format", "schema", "required")).to eq(["findings"])
      expect(review.response["id"]).to eq("msg_test")
      expect(review.duration_ms).to be >= 0
    end

    it "records exactly what was sent" do
      stub_claude
      run

      expect(WebMock).to(have_requested(:post, ClaudeHelpers::CLAUDE_URL).once.with { |sent| JSON.parse(sent.body) == review.reload.request })
    end

    it "opens no issue when there is nothing to find", :aggregate_failures do
      stub_claude

      expect { run }.not_to change(Issue, :count)
      expect(review).to be_succeeded
    end
  end

  describe "an answer that can't be trusted" do
    def problem
      run
      expect(job.issues).to be_empty
      expect(review).to be_succeeded
      review.findings.sole["problem"]
    end

    it "rejects a quote that isn't in the note" do
      stub_claude(finding(note, quote: "Ninety hours waiting for a bay."))
      expect(problem).to eq("The quote isn't in the note.")
    end

    it "rejects an empty quote" do
      stub_claude(finding(note, quote: " "))
      expect(problem).to eq("The quote isn't in the note.")
    end

    it "rejects a note from another job" do
      stub_claude(finding(create(:note, body: "Nine hours.")))
      expect(problem).to eq("That note isn't on this job.")
    end

    it "rejects a wait inside the free allowance" do
      stub_claude(finding(note, quantity: 2))
      expect(problem).to start_with("Inside the free allowance")
    end

    it "rejects a quantity of zero" do
      stub_claude(finding(note, quantity: 0))
      expect(problem).to eq("The quantity has to be more than zero.")
    end

    it "forgives line breaks, curly quotation marks and the case of the charge type" do
      stub_claude(finding(note, quote: 'Nine hours waiting for a bay. The dockmaster said "soon".', charge_type: "Docking_Wait"))
      run

      expect(job.issues.sole.amount).to eq(1_050)
    end

    it "uses only the first of two findings of the same type", :aggregate_failures do
      stub_claude(finding(note), finding(note, quantity: 3))
      run

      expect(job.issues.sole.amount).to eq(1_050)
      expect(review.findings.last["problem"]).to eq("Claude reported this charge type twice.")
    end
  end

  describe "reviewing a job again" do
    before do
      stub_claude(finding(note))
      described_class.new(create(:review, job:)).call
    end

    it "updates the open issue instead of adding another", :aggregate_failures do
      stub_claude(finding(note, quantity: 10))

      expect { run }.not_to change(Issue, :count)
      expect(job.issues.sole).to have_attributes(amount: 1_200, review:)
    end

    it "doesn't bring back an issue the manager dismissed" do
      job.issues.sole.update!(status: :dismissed, dismissal_reason: "We like that dockmaster.")
      run

      expect(job.issues.sole).to be_dismissed
    end
  end

  describe "when there is no usable answer" do
    def error
      run
      expect(review).to be_failed
      expect(job.issues).to be_empty
      review.error
    end

    it "explains a refusal" do
      stub_claude(stop_reason: "refusal", text: "")
      expect(error).to eq("Claude declined to answer.")
    end

    it "explains an answer that was cut off, and keeps its cost", :aggregate_failures do
      stub_claude(stop_reason: "max_tokens", text: '{"findings": [{"quo')
      expect(error).to eq("Claude's answer was cut off before it finished.")
      expect(review.reload.cost_usd).to eq(0.014)
    end

    it "explains a rejected key" do
      stub_claude_error(401, "invalid x-api-key")
      expect(error).to include("didn't accept the API key")
    end

    it "explains a missing key without calling Claude", :aggregate_failures do
      stub_const("ENV", ENV.to_h.except("ANTHROPIC_API_KEY"))
      expect(error).to include("There is no API key")
      expect(WebMock).not_to have_requested(:post, ClaudeHelpers::CLAUDE_URL)
    end

    it "passes on other errors, such as having no credit" do
      stub_claude_error(400, "Your credit balance is too low")
      expect(error).to eq("Claude returned an error (400): Your credit balance is too low")
    end

    it "explains a timeout" do
      stub_request(:post, ClaudeHelpers::CLAUDE_URL).to_timeout
      expect(error).to match(/longer than 3 minutes|Couldn't reach Claude/)
    end

    it "makes only one attempt, because each one can cost money", :aggregate_failures do
      [429, 500, 529].each do |status|
        WebMock.reset!
        stub_claude_error(status, "Busy")
        described_class.new(create(:review, job:)).call
        expect(WebMock).to have_requested(:post, ClaudeHelpers::CLAUDE_URL).once
      end
    end

    it "marks the review as failed when our own code breaks, and still raises", :aggregate_failures do
      stub_claude
      allow(UnbilledCharges::AnswerCheck).to receive(:new).and_raise(NoMethodError)

      expect { run }.to raise_error(NoMethodError)
      expect(review.reload).to be_failed
    end
  end
end
