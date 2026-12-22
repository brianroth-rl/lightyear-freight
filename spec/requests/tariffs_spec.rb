require "rails_helper"

RSpec.describe "Tariffs" do
  let(:destination) { create(:destination, name: "Ord Mantell") }

  def section
    get destination_path(destination, tab: "tariff")
    Nokogiri::HTML(response.body).at_css("#tariffs")
  end

  def rows
    section.css("tbody tr").map { |row| row.css("td").first(4).map { |cell| cell.text.strip } }
  end

  it "adds a rate", :aggregate_failures do
    expect(section.text).to include("No tariff here.")
    post destination_tariffs_path(destination), params: { tariff: { rate: "7.5", starts_on: Date.current } }

    expect(response).to redirect_to("/destinations/ord-mantell?tab=tariff#details")
    expect(rows).to eq([["7.5%", Date.current.strftime("%-d %b %Y"), "Further notice", "Current"]])
    expect(Nokogiri::HTML(response.body).at_css("[aria-label=Summary]").text.squish).to include("Tariff 7.5%")
  end

  it "explains a problem and keeps what was typed", :aggregate_failures do
    post destination_tariffs_path(destination), params: { tariff: { rate: "120", starts_on: Date.yesterday } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Rate must be a number from 0 to 100", "Start date can&#39;t be in the past", 'value="120')
    expect(Tariff.count).to eq(0)
  end

  it "shows past, current and coming rates, and only lets coming ones be changed", :aggregate_failures do
    travel_to(Time.utc(2026, 12, 1)) { create(:tariff, destination:, rate: 5) }
    travel_to(Time.utc(2026, 12, 10)) { create(:tariff, destination:, rate: 0) }
    travel_to(Time.utc(2026, 12, 20))
    coming = create(:tariff, destination:, rate: 8, starts_on: Date.new(2027, 1, 1))

    expect(rows).to eq([["8%", "1 Jan 2027", "Further notice", "Coming"], ["0%", "10 Dec 2026", "31 Dec 2026", "Current"],
                        ["5%", "1 Dec 2026", "9 Dec 2026", "Past"]])
    expect(section.css("tbody a").pluck("href")).to eq([edit_destination_tariff_path(destination, coming)])
    expect(section.css("tbody form").size).to eq(1)
  end

  it "changes and deletes a coming rate", :aggregate_failures do
    tariff = create(:tariff, destination:, starts_on: Date.tomorrow)
    get edit_destination_tariff_path(destination, tariff)
    expect(response.body).to include("Change a tariff rate")
    patch destination_tariff_path(destination, tariff), params: { tariff: { rate: "9" } }
    expect(tariff.reload.rate).to eq(9)
    delete destination_tariff_path(destination, tariff)
    expect(Tariff.count).to eq(0)
  end

  it "leaves a rate that has started alone", :aggregate_failures do
    tariff = create(:tariff, destination:, rate: 5)
    patch destination_tariff_path(destination, tariff), params: { tariff: { rate: "9" } }
    expect(flash[:alert]).to include("already started")
    delete destination_tariff_path(destination, tariff)
    expect(tariff.reload.rate).to eq(5)

    get edit_destination_tariff_path(create(:destination), tariff)
    expect(response).to have_http_status(:not_found)
  end
end
