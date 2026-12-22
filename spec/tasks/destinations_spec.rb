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

  it "fills in pictures and facts where there are none, and keeps what is there", :aggregate_failures do
    kessel = create(:destination, name: "Kessel", climate: "My own climate")
    done = create(:destination, name: "Naboo", picture_url: "https://example.com/mine.png")
    create(:destination, name: "Ord Mantell")
    fill = -> { Rake::Task["destinations:profiles"].tap(&:reenable).invoke }

    expect { fill.call }.to output("Filled in 1 destinations.\n").to_stdout
    expect(kessel.reload).to have_attributes(climate: "My own climate", population: "10,000", moons: 3)
    expect(done.reload).to have_attributes(picture_url: "https://example.com/mine.png", population: nil)
    expect { fill.call }.to output("Filled in 0 destinations.\n").to_stdout
  end

  it "has two pictures and a wiki page for every place, all from the wiki", :aggregate_failures do
    Seeds::Generator.destinations.each do |place|
      expect(place.values_at("picture_url", "scenery_url")).to all(start_with("https://static.wikia.nocookie.net/starwars/")), place["name"]
      expect(place["wiki_url"]).to start_with("https://starwars.fandom.com/wiki/"), place["name"]
    end
  end
end
