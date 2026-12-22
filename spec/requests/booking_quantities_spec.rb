require "rails_helper"

RSpec.describe "Booking by quantity" do
  let(:seller) { create(:account, items: [Item.new(name: "Rifles", unit_weight_kg: 4.5), Item.new(name: "Tanks", unit_weight_kg: 50_000)]) }
  let(:booking) { create(:booking, seller:, cargo: "Rifles", mass_tonnes: nil, quoted_price: 900) }

  # Makes the two systems ones we serve, and gives the price something to go by.
  before { create(:job, promised_at: 1.month.ago, mass_tonnes: 400) }

  def autosave(**fields)
    patch booking_path(booking), params: { booking: fields }, as: :turbo_stream
    booking.reload
    Nokogiri::HTML5.fragment(response.body).css("turbo-stream").pluck("target")
  end

  it "works out the weight, rounded up, and follows the item", :aggregate_failures do
    expect(autosave(quantity: "500")).to include("field_quantity", "field_mass_tonnes", "field_pilot_id")
    expect(response.body).to include("4.5 kg each")
    expect(booking).to have_attributes(quantity: 500, mass_tonnes: 3, hand_set: ["quantity"])
    # The weight is sent back even if it is the same, because the page empties it.
    expect(autosave(quantity: "501")).to include("field_mass_tonnes")
    autosave(cargo: "Tanks", quantity: "3")
    expect(booking).to have_attributes(quantity: 3, mass_tonnes: 150)
    autosave(quantity: "")
    expect(booking).to have_attributes(quantity: nil, mass_tonnes: nil)
  end

  it "lets a typed weight replace the quantity", :aggregate_failures do
    autosave(quantity: "500")
    expect(autosave(mass_tonnes: "9")).to include("field_quantity")
    expect(booking).to have_attributes(quantity: nil, mass_tonnes: 9, hand_set: ["mass_tonnes"])
  end

  it "keeps the quantity until there is an item to weigh", :aggregate_failures do
    booking.update!(cargo: nil)
    autosave(quantity: "2")
    expect(booking.mass_tonnes).to be_nil
    autosave(cargo: "Tanks")
    expect(booking.mass_tonnes).to eq(100)
  end

  it "refuses a quantity that makes no sense", :aggregate_failures do
    { "0" => "Quantity must be greater than 0", "1.5" => "Quantity must be an integer", "lots" => "Quantity is not a number" }.each do |quantity, message|
      autosave(quantity:)
      expect(response.body).to include(message)
    end
    autosave(cargo: "Tanks", quantity: "3000")
    expect(response.body).to include("Together they weigh more than 100,000 metric tons")
    expect(booking.quantity).to be_nil
  end

  it "keeps the quantity on the job, and shows it with the item's weight", :aggregate_failures do
    patch booking_path(booking), params: { booking: { quantity: "1500", mass_tonnes: "", quoted_price: "950" }, book: "1" }
    job = Job.last
    expect(job).to have_attributes(quantity: 1_500, mass_tonnes: 7)
    get job_path(job)
    expect(Nokogiri::HTML(response.body).css("dd").map(&:text)).to include("1,500", "7 metric tons")
    get account_path(seller, tab: "items")
    expect(Nokogiri::HTML(response.body).css("tbody td").map(&:text)).to eq(["Rifles", "4.5 kg", "Tanks", "50 metric tons"])
  end
end
