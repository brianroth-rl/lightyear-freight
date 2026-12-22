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

    expect { load_destinations }.to output("Added 27 destinations and 29 lanes.\n").to_stdout
    expect { load_destinations }.to output("Added 0 destinations and 0 lanes.\n").to_stdout
    expect(mine.reload.region).to eq("My own region")
  end

  it "covers everywhere the seeds send jobs, each in its own place on the map", :aggregate_failures do
    Seeds::Generator.new.call
    Seeds::History.new.call

    expect(Destination.count).to eq(28)
    expect(Job.pluck(:origin, :destination).flatten.uniq - Destination.pluck(:name)).to be_empty
    expect(Destination.distinct.pluck(:map_x, :map_y).size).to eq(28)
  end
end
