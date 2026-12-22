require "rails_helper"

RSpec.describe "License weight limits" do
  let(:light) { create(:pilot, name: "Ric Olie", licence: "Light freight") }
  let(:booking) { create(:booking, pilot: light, mass_tonnes: 250) }

  before { create(:job, promised_at: 1.month.ago, mass_tonnes: 400) }

  def page = Nokogiri::HTML(response.body)

  it "has a limit for each license, and refuses a license we don't know", :aggregate_failures do
    { "Light freight" => 250, "Secure freight" => 250, "Passenger" => 100 }.each do |licence, limit|
      pilot = build(:pilot, licence:)
      expect([pilot.can_carry?(limit), pilot.can_carry?(limit + 1)]).to eq([true, false]), licence
    end
    expect(build(:pilot, licence: "Heavy freight").can_carry?(100_000)).to be(true)
    expect(build(:pilot, licence: "Express")).not_to be_valid
  end

  it "books up to the limit, and not over it", :aggregate_failures do
    expect(build(:booking, pilot: light, mass_tonnes: 250)).to be_valid(:book)
    patch booking_path(booking), params: { booking: { mass_tonnes: "251", quoted_price: "900" }, book: "1" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(page.at_css("[role=alert]").text).to include("Pilot can't carry 251 metric tons. Ric Olie's license covers up to 250")
    expect(booking.reload.job).to be_nil
  end

  it "saves the weight, warns, and offers only pilots who can take it", :aggregate_failures do
    create(:pilot, name: "Shara Bey", licence: "Passenger")
    create(:pilot, name: "Borvo", licence: "Heavy freight")
    patch booking_path(booking), params: { booking: { mass_tonnes: "300" } }, as: :turbo_stream
    expect(booking.reload.mass_tonnes).to eq(300)
    expect(response.body).to include("license covers up to 250 metric tons, so they can't take this job")

    get booking_path(booking)
    options = page.css("[data-pilot-list] label").to_h { |row| [row.at_css(".font-medium").text.squish, row.at_css("input").key?("disabled")] }
    expect(options).to include("Shara Bey" => true, "Borvo" => false, "Ric Olie" => false)
    expect(BookingChat::Prompt.facts(booking)[:pilot]).to include(load_is_over_license_limit_of: 250)
  end

  it "tells Claude the limits, and only about pilots who can take the load", :aggregate_failures do
    create(:pilot, name: "Borvo", licence: "Heavy freight")
    pilots = lambda do
      answer = BookingChat::Tools.new(booking).answer([{ "id" => "a", "name" => "pilots", "input" => {} }]).sole
      JSON.parse(answer[:content]).to_h { |pilot| pilot.values_at("name", "weight_limit_metric_tons") }
    end
    expect(pilots.call).to include("Ric Olie" => 250, "Borvo" => "none")
    booking.update!(mass_tonnes: 251)
    expect(pilots.call.keys).to include("Borvo")
    expect(pilots.call.keys).not_to include("Ric Olie")
  end

  it "shows the limit on the pilot's page" do
    get pilot_path(light)
    expect(response.body).to include("Light freight up to 250 metric tons")
  end
end
