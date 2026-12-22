require "rails_helper"

RSpec.describe "The look of the app" do
  let!(:naboo) { create(:destination, name: "Naboo", map_x: 100, map_y: 500) }
  let!(:tatooine) { create(:destination, name: "Tatooine", map_x: 300, map_y: 500) }

  before { Lane.create!(from: naboo, to: tatooine) }

  it "titles each page in English, with Aurebesh only as decoration" do
    get destinations_path

    title = Nokogiri::HTML(response.body).at_css("h1")
    expect(title.text).to eq("Star systems")
    expect(title["data-aurebesh"]).to eq("Star systems")
  end

  it "shows each job being flown on the star map, linked to the job" do
    pilot = create(:pilot, name: "Ric Olie")
    flying = create(:job, :in_transit, pilot:, origin: "Naboo", destination: "Tatooine", travel_hours: 80, picked_up_at: 40.hours.ago)
    create(:job, origin: "Naboo", destination: "Tatooine")
    get destinations_path

    ships = Nokogiri::HTML(response.body).css("[data-ship]")
    expect(ships.pluck("data-ship")).to eq([flying.reference])
    expect(ships.first["href"]).to eq(job_path(flying))
    expect(ships.first["aria-label"]).to eq("Ric Olie with #{flying.reference}, Naboo to Tatooine")
    expect(ships.first.at_css("path")["transform"]).to eq("translate(200 500) rotate(0)")
  end

  it "serves the Aurebesh font from the app" do
    path = Rails.application.assets.load_path.find("AurebeshAF-Canon.otf")

    expect(path).to be_present
  end
end
