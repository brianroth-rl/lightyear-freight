require "rails_helper"
require "rake"
require Rails.root.join("db/seeds/history")

RSpec.describe "rake history:load" do
  before { Rails.application.load_tasks unless Rake::Task.task_defined?("history:load") }

  def run_task
    Rake::Task["history:load"].reenable
    Rake::Task["history:load"].invoke
  end

  it "needs a company to add to" do
    expect { run_task }.to raise_error(SystemExit).and output(/no company yet/).to_stderr
  end

  it "won't add the history twice" do
    create(:job, reference: "LF-0001")

    expect { run_task }.to raise_error(SystemExit).and output(/already here/).to_stderr
    expect(Job.count).to eq(1)
  end
end
