require "rails_helper"

RSpec.describe LabelNotesJob do
  let!(:jobs) { Array.new(3) { create(:note, job: create(:job, :delivered), body: "Nothing to report.").job } }
  let(:run) { create(:label_run, planned_count: 3) }

  it "labels the jobs and keeps count", :aggregate_failures do
    stub_claude_by_job { { events: [] } }
    described_class.perform_now(run.id)

    expect(run.reload).to have_attributes(status: "finished", labelled_count: 3, failed_count: 0, error: nil)
    expect(run.cost_usd).to be_positive
    expect(JobLabel.count).to eq(3)
  end

  it "never labels more jobs than the manager was shown a price for" do
    stub_claude_by_job { { events: [] } }
    described_class.perform_now(create(:label_run, planned_count: 2).id)

    expect(JobLabel.count).to eq(2)
  end

  it "records a failure", :aggregate_failures do
    stub_claude_error(500, "Overloaded")
    described_class.perform_now(run.id)

    expect(run.reload).to have_attributes(status: "failed", labelled_count: 0, failed_count: 3)
    expect(run.error).to match(/\ALF-\d+: /)
  end

  it "doesn't pay again for a run that has already started" do
    request = stub_claude_by_job { { events: [] } }
    run.running!
    described_class.perform_now(run.id)

    expect(request).not_to have_been_requested
  end
end
