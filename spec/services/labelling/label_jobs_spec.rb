require "rails_helper"

RSpec.describe Labelling::LabelJobs do
  let(:labeller) { described_class.new(model: "claude-haiku-5-5") }

  def noted_jobs(count)
    Array.new(count) { create(:note, job: create(:job, :delivered), body: "Two hours at the customer's bay.").job }
  end

  def stub_waiting
    stub_claude_by_job do |job|
      note = job["notes"].first
      { events: [{ quote: note["text"], note_id: note["id"], what: "waiting", cause: "customer", quantity: 2 }] }
    end
  end

  it "labels each delivered job that has notes, matching every answer to its own job", :aggregate_failures do
    jobs = noted_jobs(7)
    create(:job, :delivered)
    create(:note, job: create(:job, :in_transit))
    stub_waiting
    labeller.call

    expect(JobLabel.pluck(:job_id)).to match_array(jobs.map(&:id))
    JobLabel.find_each do |label|
      expect(label.accepted_events.sole).to include("what" => "waiting", "note_id" => label.job.notes.sole.id)
      expect(label).to have_attributes(model: "claude-haiku-5-5", prompt_version: Labelling::Prompt.version, cost_usd: 0.00035)
    end
  end

  it "pays for a job again only when its notes or the prompt change", :aggregate_failures do
    changed, outdated, = noted_jobs(3)
    stub_waiting
    labeller.call
    expect(JobLabel.jobs_to_label).to be_empty

    create(:note, job: changed, body: "Forgot to say: it rained.")
    outdated.label.update!(prompt_version: "older")
    expect(JobLabel.jobs_to_label).to contain_exactly(changed, outdated)

    expect { labeller.call }.not_to change(JobLabel, :count)
    expect(JobLabel.jobs_to_label).to be_empty
  end

  it "stops when calls keep failing, and saves nothing for them", :aggregate_failures do
    noted_jobs(12)
    stub_claude_error(401, "invalid x-api-key")
    errors = []
    labeller.call { |_job, reply| errors << reply.error }

    expect(errors.size).to eq(Labelling::AskAll::AT_ONCE)
    expect(errors).to all(include("didn't accept the API key"))
    expect(JobLabel.count).to eq(0)
  end

  it "reports the cost of an answer that was cut off" do
    noted_jobs(1)
    stub_claude(stop_reason: "max_tokens", text: "{")
    replies = []
    labeller.call { |_job, reply| replies << reply }

    expect(replies.sole).to have_attributes(cost_usd: 0.00035, error: "Claude's answer was cut off before it finished.")
  end

  it "sends the notes and timeline but not the invoice", :aggregate_failures do
    job = noted_jobs(1).first
    create(:invoice_line, invoice: create(:invoice, job:), amount: 4_321)
    stub_waiting
    labeller.call

    expect(WebMock).to(have_requested(:post, ClaudeHelpers::CLAUDE_URL).with do |sent|
      sent.body.include?("Two hours at the customer's bay.") && sent.body.exclude?("4321")
    end)
  end
end
