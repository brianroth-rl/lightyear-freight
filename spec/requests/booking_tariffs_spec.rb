require "rails_helper"

RSpec.describe "Tariffs on bookings" do
  let(:kessel) { create(:destination, name: "Kessel") }
  let(:booking) { create(:booking, destination: "Kessel", quoted_price: 1_600, mass_tonnes: 16, promised_at: 30.days.from_now) }

  before do
    create(:job, origin: "Vega", destination: "Kessel", promised_at: 1.month.ago, quoted_price: 1_600, mass_tonnes: 40)
    create(:job, origin: "Vega", destination: "Sirius B", promised_at: 1.month.ago)
    create(:system_charge, destination: kessel, amount: 7.5)
  end

  def page = Nokogiri::HTML(response.body)

  def tariff_box
    page.at_css("#booking_tariff")&.css("dt, dd, p")&.map(&:text)&.join(" ")&.squish
  end

  def book(seen:)
    patch booking_path(booking), params: { booking: { cargo: booking.cargo }, book: "1", seen_tariff: seen }
  end

  it "shows the price, the tariff and the total", :aggregate_failures do
    get booking_path(booking)
    expect(tariff_box).to eq("Freight price 1,600 credits Tariff to Kessel, 7.5 credits per metric ton 120 credits The customer pays 1,720 credits")
    expect(page.at_css("input[name=seen_tariff]")["value"]).to eq("7.5")

    booking.update!(quoted_price: nil, mass_tonnes: nil, hand_set: [])
    get booking_path(booking)
    expect(tariff_box).to eq("Kessel charges a tariff of 7.5 credits per metric ton.")

    booking.update!(destination: "Sirius B")
    get booking_path(booking)
    expect(tariff_box).to eq("No tariff to Sirius B.")
    expect(page.at_css("input[name=seen_tariff]")["value"]).to eq("none")
  end

  it "warns about a rate that starts before the promised time", :aggregate_failures do
    create(:system_charge, destination: kessel, amount: 9, starts_on: 40.days.from_now)
    get booking_path(booking)
    expect(tariff_box).not_to include("starts")

    create(:system_charge, destination: kessel, amount: 0, starts_on: 10.days.from_now)
    get booking_path(booking)
    expect(tariff_box).to include("The tariff ends on #{10.days.from_now.strftime('%-d %b %Y')}")

    SystemCharge.where(amount: 7.5).delete_all
    get booking_path(booking)
    expect(tariff_box).to eq("No tariff to Kessel.")

    create(:system_charge, destination: kessel, amount: 7.5)
    get booking_path(booking)
    expect(tariff_box).to include("The tariff ends on #{10.days.from_now.strftime('%-d %b %Y')}, before the promised time. This job keeps today's tariff")
  end

  it "updates the tariff when the destination changes", :aggregate_failures do
    patch booking_path(booking), params: { booking: { destination: "Sirius B" } }, as: :turbo_stream
    stream = Nokogiri::HTML(response.body).at_css("turbo-stream[target=field_quoted_price]")
    expect(stream.text.squish).to include("No tariff to Sirius B.")
  end

  it "fixes the tariff on the job when it is booked", :aggregate_failures do
    book(seen: "7.5")
    job = booking.reload.job
    expect(job).to have_attributes(quoted_price: 1_600, tariff_rate: 7.5, tariff_amount: 120, total_price: 1_720)

    get job_path(job)
    expect(page.css("dt").find { |term| term.text == "Tariff" }.next_element.text).to eq("120 credits at 7.5 credits per metric ton")
    get job_path(job, tab: "invoice")
    expect(page.at_css("#invoice").text.squish).to include("Tariff, Kessel, 7.5 credits per metric ton 120 credits", "Total 1,720 credits")
  end

  it "won't book at a tariff the manager hasn't seen", :aggregate_failures do
    expect { book(seen: "none") }.not_to change(Job, :count)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("The tariff to Kessel is now 7.5 credits per metric ton. Check the total, then book the job")
    expect(tariff_box).to include("The customer pays 1,720 credits")

    expect { book(seen: "7.5") }.to change(Job, :count).by(1)
  end

  it "says so when a tariff has ended" do
    SystemCharge.delete_all
    book(seen: "7.5")
    expect(response.body).to include("The tariff to Kessel has ended.")
  end

  it "books with no tariff where there is none" do
    booking.update!(destination: "Sirius B")
    patch booking_path(booking), params: { booking: { cargo: "Socks" }, book: "1" }
    expect(booking.reload.job).to have_attributes(tariff_rate: nil, tariff_amount: nil, total_price: 1_600)
  end

  it "gives Claude the figures, so it never works them out", :aggregate_failures do
    create(:system_charge, destination: kessel, amount: 9, starts_on: 10.days.from_now)
    expect(BookingChat::Prompt.facts(booking)[:tariff]).to eq(
      credits_per_metric_ton: 7.5, tariff_credits: 120, price_with_tariff_credits: 1_720, changes_before_promised_time: { credits_per_metric_ton: 9.0, starts_on: 10.days.from_now.to_date.iso8601 }
    )
    booking.destination = "Sirius B"
    expect(BookingChat::Prompt.facts(booking)[:tariff]).to eq("none")
    booking.destination = nil
    expect(BookingChat::Prompt.facts(booking)[:tariff]).to be_nil
    expect(BookingChat::Prompt.setup["system"]).to include("Never work out a tariff yourself")
  end
end
