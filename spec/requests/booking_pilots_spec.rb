require "rails_helper"

RSpec.describe "Choosing a pilot for a booking" do
  let!(:near) { create(:pilot, name: "Zev Senesca", licence: "Light freight") }
  let!(:far) { create(:pilot, name: "Ric Olie") }
  let(:booking) { create(:booking, pilot: nil, origin: "Naboo", destination: "Kessel", mass_tonnes: 120, promised_at: 9.days.from_now) }

  # 148 pixels is 10,000 light-years, so Endor is 100,000 from Naboo, which takes 4 days to fly.
  before do
    naboo, *others = { "Naboo" => 0, "Kessel" => 148, "Endor" => -1480 }.map { |name, map_x| create(:destination, name:, map_x: map_x + 1480, map_y: 0) }
    others.each { |to| Lane.create!(from: naboo, to:) }
    { near => "Naboo", far => "Endor" }.each { |pilot, destination| create(:job, :delivered, pilot:, destination:) }
    create(:pilot, name: "Shara Bey", licence: "Passenger")
    booking
  end

  def page = Nokogiri::HTML(response.body)
  def rows = page.css("[data-pilot-list] label").map { |row| row.text.squish }

  def change(**values)
    patch booking_path(booking), params: { booking: values }, as: :turbo_stream
  end

  it "lists the soonest first, and folds away those who can't take it", :aggregate_failures do
    get booking_path(booking)
    expect(rows.map { |row| row[/\A\w+ \w+( Soonest)?/] }).to eq(["Zev Senesca Soonest", "Ric Olie", "Shara Bey"])
    expect(rows).to match([/Already in Naboo by then/, /Flies 100,000 light-years empty from Endor/, /Shara Bey License covers up to 100 metric tons/])
    expect(page.css("[data-pilot-list] input").map { |input| input.key?("disabled") }).to eq([false, false, true])
    expect(page.at_css("[data-pilot-list] details").text).to include("1 pilot can't take this job")
  end

  it "shows only the chosen one until the manager clicks Change", :aggregate_failures do
    change(pilot_id: far.id)
    expect(booking.reload.pilot).to eq(far)
    list = page.at_css("[data-pilot-list] > details")
    expect(list.key?("open")).to be(false)
    expect(list.at_css("summary").text.squish).to include("Ric Olie", "Delivery", "Change")
    expect(list.at_css("input[checked]")["value"]).to eq(far.id.to_s)
  end

  it "keeps up with the promised time, and lets somebody who is too late be chosen", :aggregate_failures do
    change(promised_at: 5.days.from_now.to_s)
    late = page.at_css("[data-pilot-list] details label")
    expect(late.text.squish).to include("Ric Olie Too late for the promised time")
    expect(late.at_css("input").key?("disabled")).to be(false)
  end

  it "waits for the item and both ends before listing anybody", :aggregate_failures do
    item = booking.cargo
    booking.update!(origin: nil, cargo: nil)
    get booking_path(booking)
    expect(rows).to be_empty
    expect(page.at_css("#field_pilot_id").text.squish).to include("Choose an item and where it starts first.")

    change(origin: "Naboo")
    expect(page.at_css("#field_pilot_id").text.squish).to include("Choose an item first.")
    change(cargo: item)
    expect(rows.size).to eq(3)
  end

  it "still shows a pilot who was chosen before that", :aggregate_failures do
    booking.update!(origin: nil, pilot: near)
    get booking_path(booking)
    expect(page.at_css("[data-pilot-list] summary").text.squish).to include("Zev Senesca Light freight up to 250 metric tons Not flying, 0 scheduled")
    expect(page.text).not_to include("Soonest")
  end
end
