require "rails_helper"

RSpec.describe "System charges on bookings" do
  # 148 pixels is 10,000 light-years. From Vega to Kessel the way is through Scarif and Naboo.
  let(:places) { %w[Vega Scarif Naboo Kessel].each_with_index.to_h { |name, index| [name, create(:destination, name:, map_x: 148 * index, map_y: 0)] } }
  let(:kessel) { places.fetch("Kessel") }
  let(:booking) { create(:booking, origin: "Vega", destination: "Kessel", quoted_price: 1_600, mass_tonnes: 16, promised_at: 30.days.from_now) }
  let(:seen) { "tariff 7.5, docking 80, Scarif 40, Naboo 25" }

  before do
    places.each_value.each_cons(2) { |from, to| Lane.create!(from:, to:) }
    create(:destination, name: "Hoth", map_x: 0, map_y: 148)
    charge(:tariff, 7.5)
    charge(:docking_fee, 80)
    charge(:transit_fee, 40, "Scarif")
    charge(:transit_fee, 25, "Naboo")
    # Neither end pays a transit fee, and passing through costs no docking fee.
    charge(:transit_fee, 999, "Vega")
    charge(:transit_fee, 999)
    charge(:docking_fee, 999, "Scarif")
  end

  def charge(kind, amount, system = "Kessel", starts_on: Date.current)
    create(:system_charge, destination: places.fetch(system), kind:, amount:, starts_on:)
  end

  def page = Nokogiri::HTML(response.body)

  def box
    get booking_path(booking)
    box_text
  end

  def box_text
    page.at_css("#booking_charges")&.css("dt, dd, p")&.map(&:text)&.join(" ")&.squish
  end

  def book(seen)
    patch booking_path(booking), params: { booking: { cargo: booking.cargo }, book: "1", seen_charges: seen }
  end

  it "shows the price, each charge and the total", :aggregate_failures do
    expect(box).to eq("Freight price 1,600 credits Tariff to Kessel, 7.5 credits per metric ton 120 credits Docking fee at Kessel 80 credits " \
                      "Transit fees: Scarif 40, Naboo 25 65 credits The customer pays 1,865 credits")
    expect(page.at_css("input[name=seen_charges]")["value"]).to eq(seen)
  end

  it "shows what it can while the booking is half finished", :aggregate_failures do
    booking.update!(quoted_price: nil, mass_tonnes: nil, origin: nil, hand_set: [])
    expect(box).to eq("Tariff to Kessel, 7.5 credits per metric ton Needs a weight Docking fee at Kessel 80 credits Transit fees appear here once there is an origin.")
    booking.update!(origin: "Vega", destination: "Hoth")
    expect(box).to eq("No system charges on this trip.")
    expect(page.at_css("input[name=seen_charges]")["value"]).to eq("none")
    booking.update!(destination: nil)
    expect(box).to be_nil
  end

  it "warns about amounts that change before the promised time", :aggregate_failures do
    charge(:tariff, 9, starts_on: 40.days.from_now)
    charge(:docking_fee, 80, starts_on: 5.days.from_now)
    charge(:docking_fee, 10, "Naboo", starts_on: 5.days.from_now)
    expect(box).not_to include("promised time")

    charge(:tariff, 8, starts_on: 10.days.from_now)
    charge(:transit_fee, 0, "Scarif", starts_on: 12.days.from_now)
    dates = [10, 12].map { |days| days.days.from_now.strftime("%-d %b %Y") }
    expect(box).to include("The tariff at Kessel changes to 8 credits per metric ton on #{dates.first}. The transit fee at Scarif ends on #{dates.last}. " \
                           "That is before the promised time, but this job keeps today's charges")
  end

  it "updates the charges when either end changes", :aggregate_failures do
    patch booking_path(booking), params: { booking: { origin: "Naboo" } }, as: :turbo_stream
    stream = Nokogiri::HTML(response.body).at_css("turbo-stream[target=field_quoted_price]")
    expect(stream.text.squish).to include("Docking fee at Kessel")
    expect(stream.text.squish).not_to include("Transit fees")
    patch booking_path(booking), params: { booking: { destination: "Hoth" } }, as: :turbo_stream
    expect(response.body).to include("No system charges on this trip.")
  end

  it "fixes them on the job when it is booked", :aggregate_failures do
    book(seen)
    job = booking.reload.job
    expect(job).to have_attributes(quoted_price: 1_600, tariff_rate: 7.5, tariff_amount: 120, docking_fee: 80, transit_fees: [["Scarif", 40], ["Naboo", 25]], total_price: 1_865)

    get job_path(job)
    facts = page.css("dt").to_h { |term| [term.text, term.next_element.text.squish] }
    expect(facts).to include("Tariff" => "120 credits at 7.5 credits per metric ton", "Docking fee" => "80 credits",
                             "Transit fees" => "65 credits: Scarif 40, Naboo 25", "Price with charges" => "1,865 credits")
    get job_path(job, tab: "invoice")
    expect(page.at_css("#invoice").text.squish).to include("Docking fee, Kessel 80 credits", "Transit fees: Scarif 40, Naboo 25 65 credits", "Total 1,865 credits")
  end

  it "won't book at charges the manager hasn't seen", :aggregate_failures do
    ["none", "tariff 7.5, docking 80, Scarif 30, Naboo 25"].each do |old|
      expect { book(old) }.not_to change(Job, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("The system charges are different now. Check the total, then book the job")
      expect(box_text).to include("The customer pays 1,865 credits")
    end
    expect { book(seen) }.to change(Job, :count).by(1)
  end

  it "books with none where there are none" do
    SystemCharge.delete_all
    book("none")
    expect(booking.reload.job).to have_attributes(tariff_rate: nil, tariff_amount: nil, docking_fee: nil, transit_fees: nil, total_price: 1_600)
  end

  it "gives Claude the figures, so it never works them out", :aggregate_failures do
    charge(:tariff, 9, starts_on: 10.days.from_now)
    expect(BookingChat::Prompt.facts(booking)[:system_charges]).to eq(
      tariff_credits_per_metric_ton: 7.5, tariff_credits: 120, docking_fee_credits: 80, transit_fees: [{ system: "Scarif", credits: 40 }, { system: "Naboo", credits: 25 }],
      total_charges_credits: 265, price_with_charges_credits: 1_865,
      changes_before_promised_time: [{ system: "Kessel", kind: "tariff", amount: 9.0, starts_on: 10.days.from_now.to_date.iso8601 }]
    )
    booking.destination = "Hoth"
    expect(BookingChat::Prompt.facts(booking)[:system_charges]).to eq("none")
    booking.destination = nil
    expect(BookingChat::Prompt.facts(booking)[:system_charges]).to be_nil
    expect(BookingChat::Prompt.setup["system"]).to include("Never work out a charge yourself")
  end
end
