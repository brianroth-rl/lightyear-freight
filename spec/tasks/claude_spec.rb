require "rails_helper"
require "rake"

RSpec.describe "The claude rake tasks" do
  before do
    Rails.application.load_tasks unless Rake::Task.task_defined?("claude:score")
    allow(Scoring::RunScore).to receive(:scenarios).and_return(
      [{ "reference" => "LF-9001", "trap" => "own_fault", "notes" => [{}], "expected" => [] }]
    )
    create(:note, job: create(:job, reference: "LF-9001"))
    stub_claude
  end

  # Returns everything printed, including the message when a task aborts.
  def run_task(name, typed: "", env: {})
    stub_const("ENV", ENV.to_h.merge(env))
    allow($stdin).to receive(:gets).and_return(typed)
    Rake::Task[name].reenable
    output = StringIO.new
    original = [$stdout, $stderr]
    $stdout = $stderr = output
    begin
      Rake::Task[name].invoke
    rescue SystemExit
      nil
    ensure
      $stdout, $stderr = original
    end
    output.string
  end

  it "spends nothing unless the answer is y", :aggregate_failures do
    ["", "\n", "n\n", nil].each do |typed|
      expect(run_task("claude:score", typed:)).to include("This makes 1 calls to claude-opus-5-5", "Nothing was sent.")
    end
    expect(WebMock).not_to have_requested(:post, ClaudeHelpers::CLAUDE_URL)
  end

  it "scores after a y and prints the report", :aggregate_failures do
    output = run_task("claude:score", typed: "y\n")

    expect(output).to include("ok  LF-9001", "fooled by 0 of 1 traps", "Recent runs")
    expect(ScoreRun.sole).to be_complete
  end

  it "estimates the cost from earlier calls" do
    create(:review, cost_usd: 0.25)

    expect(run_task("claude:score")).to include("about $0.25")
  end

  it "can try another model, but only one it knows the price of", :aggregate_failures do
    run_task("claude:score", typed: "y\n", env: { "MODEL" => "claude-haiku-5-5" })
    expect(ScoreRun.sole.model).to eq("claude-haiku-5-5")
    expect(WebMock).to(have_requested(:post, ClaudeHelpers::CLAUDE_URL).with { |sent| JSON.parse(sent.body)["model"] == "claude-haiku-5-5" })

    expect(run_task("claude:score", typed: "y\n", env: { "MODEL" => "gpt" })).to include("Unknown model: gpt")
  end

  it "warns when notes have changed" do
    create(:note, job: Job.sole)

    expect(run_task("claude:score")).to include("Notes were added or are missing on LF-9001")
  end

  it "shows earlier runs, and one in full", :aggregate_failures do
    expect(run_task("claude:scores")).to include("No score runs yet.")
    run = create(:score_run, instructions: "Find the charges.")

    expect(run_task("claude:scores")).to include("abcd1234")
    expect(run_task("claude:scores", env: { "RUN" => run.id.to_s })).to include("Find the charges.")
  end

  describe "labelling" do
    before { stub_claude(text: { events: [] }.to_json) }

    let!(:jobs) { Array.new(3) { create(:note, job: create(:job, :delivered)).job } }

    it "spends nothing unless the answer is y", :aggregate_failures do
      expect(run_task("claude:label", typed: "n\n")).to include("This makes 3 calls to claude-haiku-5-5", "Nothing was sent.")
      expect(WebMock).not_to have_requested(:post, ClaudeHelpers::CLAUDE_URL)
    end

    it "labels up to the limit, then carries on with the rest", :aggregate_failures do
      expect(run_task("claude:label", typed: "y\n", env: { "LIMIT" => "2" })).to include("Labeled 2 jobs", "1 still to do.")
      expect(run_task("claude:label", typed: "y\n")).to include("This makes 1 calls", "0 still to do.")
      expect(run_task("claude:label", typed: "y\n")).to include("already labeled")
      expect(JobLabel.pluck(:job_id)).to match_array(jobs.map(&:id))
    end

    it "says what failed" do
      stub_claude_error(400, "Your credit balance is too low")

      expect(run_task("claude:label", typed: "y\n")).to include("Labeled 0 jobs", "3 still to do.", "credit balance is too low")
    end

    it "won't score labels without the history" do
      expect(run_task("claude:score_labels", typed: "y\n")).to include("Run rake history:load first")
    end

    it "shows earlier label scores, and one in full", :aggregate_failures do
      expect(run_task("claude:label_scores")).to include("No label score runs yet.")
      run = create(:label_score_run)

      expect(run_task("claude:label_scores")).to include("abcd1234")
      expect(run_task("claude:label_scores", env: { "RUN" => run.id.to_s })).to include("Label the notes.")
    end
  end

  describe "scoring bookings" do
    it "asks first, and needs the seeded company", :aggregate_failures do
      expect(run_task("claude:score_bookings", typed: "n\n")).to include("This sends 14 messages in 12 chats to claude-opus-5-5", "Nothing was sent.")
      expect(run_task("claude:score_bookings", typed: "y\n")).to include("Not in the database: The Left Sock Foundation")
      expect(WebMock).not_to have_requested(:post, ClaudeHelpers::CLAUDE_URL)
    end

    it "shows earlier runs, and one in full", :aggregate_failures do
      expect(run_task("claude:booking_scores")).to include("No booking score runs yet.")
      run = BookingScoreRun.create!(model: "claude-opus-5-5", prompt_version: "abcd1234", instructions: "Book the job.", planned_count: 1)

      expect(run_task("claude:booking_scores")).to include("abcd1234")
      expect(run_task("claude:booking_scores", env: { "RUN" => run.id.to_s })).to include("Book the job.")
    end
  end
end
