require "rails_helper"
require "rake"
require Rails.root.join("db/seeds/history")

RSpec.describe "rake destinations:load" do
  before { Rails.application.load_tasks unless Rake::Task.task_defined?("destinations:load") }

  def load_destinations
    Rake::Task["destinations:load"].reenable
    Rake::Task["destinations:load"].invoke
  end

  it "adds only what is missing, and changes nothing else", :aggregate_failures do
    mine = create(:destination, name: "Kessel", region: "My own region")

    expect { load_destinations }.to output("Added 13 destinations.\n").to_stdout
    expect { load_destinations }.to output("Added 0 destinations.\n").to_stdout
    expect(mine.reload.region).to eq("My own region")
  end

  it "covers everywhere the seeds send jobs" do
    Seeds::Generator.new.call
    Seeds::History.new.call

    expect(Destination.pluck(:name)).to match_array(Job.systems)
  end
end
