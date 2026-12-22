require "rails_helper"

RSpec.describe "Distances" do
  # 148 pixels is 10,000 light-years, so Kessel is 30,000 from Naboo, by way of Scarif.
  before do
    naboo = create(:destination, name: "Naboo", map_x: 0, map_y: 0)
    scarif = create(:destination, name: "Scarif", map_x: 148, map_y: 0)
    kessel = create(:destination, name: "Kessel", map_x: 148, map_y: 296)
    Lane.create!(from: naboo, to: scarif)
    Lane.create!(from: scarif, to: kessel)
  end

  def page = Nokogiri::HTML(response.body)

  def book(origin, destination)
    booking = create(:booking, origin:, destination:)
    expect(booking.book).to eq(:booked)
    booking.job
  end

  it "fixes the distance and route when a job is booked", :aggregate_failures do
    job = book("Naboo", "Kessel")
    expect(job.reload).to have_attributes(distance_light_years: 30_000, route_stops: %w[Naboo Scarif Kessel], travel_hours: 77, distance_price: -100)
    older = create(:job, origin: "Naboo", destination: "Kessel")

    Lane.create!(from: Destination.find_by!(name: "Naboo"), to: Destination.find_by!(name: "Kessel"))
    expect(job.travel_route).to have_attributes(distance: 30_000, stops: %w[Naboo Scarif Kessel])
    expect(older.travel_route.stops).to eq(%w[Naboo Kessel])
  end

  it "shows the distance and route on the job and its invoice", :aggregate_failures do
    job = create(:job, :delivered, origin: "Naboo", destination: "Kessel")
    get job_path(job)
    expect(page.text.squish).to include("Distance 30,000 light-years", "Naboo → Scarif → Kessel")
    expect(page.css("#route p a").pluck("href")).to eq(%w[/destinations/naboo /destinations/scarif /destinations/kessel])
    expect(page.at_css("#route polyline")["points"]).to eq("0,0 148,0 148,296")

    get invoice_path(create(:invoice, job:))
    expect(page.text.squish).to include("Distance30,000 light-years")
  end

  it "copes with a place that isn't on the map", :aggregate_failures do
    create(:job, origin: "Vega", destination: "Sirius B")
    job = book("Vega", "Sirius B")
    expect(job.distance_light_years).to be_nil
    [job_path(job), jobs_path, jobs_path(q: { s: "distance asc" }), invoice_path(create(:invoice, job:)), booking_path(create(:booking))].each do |path|
      get path
      expect(response).to have_http_status(:ok), path
      expect(page.css("dt").map(&:text)).not_to include("Distance")
    end
  end

  it "sorts jobs by distance, whether it was kept or not", :aggregate_failures do
    far = book("Naboo", "Kessel")
    near = create(:job, origin: "Naboo", destination: "Scarif")
    middle = create(:job, origin: "Kessel", destination: "Scarif")
    { "asc" => [near, middle, far], "desc" => [far, middle, near] }.each do |direction, order|
      get jobs_path(status: "all", q: { s: "distance #{direction}" })
      expect(assigns(:jobs).to_a).to eq(order)
    end
    expect(page.at_css("tbody tr").text).to include("30,000")
  end

  it "shows the distance on the booking form, and updates it when either end changes", :aggregate_failures do
    booking = create(:booking, origin: "Naboo", destination: "Kessel")
    get booking_path(booking)
    expect(page.at_css("#booking_trip").text).to include("30,000 light-years, by way of Scarif.")

    patch booking_path(booking), params: { booking: { origin: "Scarif" } }, as: :turbo_stream
    expect(response.body).to include("20,000 light-years, direct.")
  end

  it "won't book a promised time that the trip can't meet", :aggregate_failures do
    travel_to(Time.utc(2026, 12, 10, 12))
    booking = create(:booking, origin: "Naboo", destination: "Kessel", promised_at: Time.utc(2026, 12, 13, 17), quoted_price: 1_500)
    get booking_path(booking)
    text = page.at_css("#booking_trip").text.squish
    expect(text).to include("The trip takes about 3.2 days. Allowing time to pick it up, the earliest delivery is 13 Dec 2026, 18:00.")
    expect(text).not_to include("too soon")
    expect(page.at_css("#booking_promised_at")["min"]).to eq("2026-12-13T18:00")

    patch booking_path(booking), params: { booking: { promised_at: "2026-12-13T16:59" } }, as: :turbo_stream
    expect(response.body).to include("The promised time is too soon for this trip.")
    expect(BookingChat::Prompt.facts(booking.reload)[:trip]).to eq(
      distance_light_years: 30_000, stops: %w[Naboo Scarif Kessel], travel_days: 3.2,
      earliest_delivery: "2026-12-13 18:00", promised_too_soon: true
    )

    message = "Promised time has to be 13 Dec 2026, 18:00 or later, because the trip takes about 3.2 days"
    expect { patch booking_path(booking), params: { booking: { cargo: "Socks" }, book: "1" } }.not_to change(Job, :count)
    expect(page.at_css("[role=alert]").text).to include(message)
    booking.update!(promised_at: Time.utc(2026, 12, 13, 17))
    expect(booking.book).to eq(:booked)
    get job_path(booking.job)
    expect(page.text.squish).to include("Travel time About 3.2 days")
  end

  it "moves the earliest time that can be chosen when either end changes", :aggregate_failures do
    travel_to(Time.utc(2026, 12, 10, 12, 45))
    booking = create(:booking, origin: "Naboo", destination: "Kessel")
    patch booking_path(booking), params: { booking: { destination: "Scarif" } }, as: :turbo_stream
    expect(response.body).to include('target="field_promised_at"', 'min="2026-12-13T00:00"')
  end

  it "keeps the suggested price in step with the distance, until a price is set by hand", :aggregate_failures do
    create(:job, mass_tonnes: 40, quoted_price: 1_650, promised_at: 1.month.ago)
    booking = create(:booking, origin: nil, destination: "Kessel", quoted_price: nil)
    change = ->(fields) { patch booking_path(booking), params: { booking: fields }, as: :turbo_stream }
    change.call(mass_tonnes: "40")
    change.call(mass_tonnes: "41")
    expect(booking.reload.quoted_price).to eq(1_650)

    change.call(origin: "Naboo")
    expect(booking.reload.quoted_price).to eq(1_550)
    expect(Nokogiri::HTML5.fragment(response.body).at_css("[target=field_quoted_price] template").inner_html).to include("taken off for a shorter trip")
    expect(BookingChat::Prompt.facts(booking)[:suggested_price]).to eq(credits: 1_550, for_distance_credits: -100)

    change.call(quoted_price: "1234")
    change.call(origin: "Scarif")
    expect(booking.reload.quoted_price).to eq(1_234)
  end

  it "won't book at a price that the trip has just changed", :aggregate_failures do
    create(:job, mass_tonnes: 40, quoted_price: 1_650, promised_at: 1.month.ago)
    booking = create(:booking, origin: "Scarif", destination: "Kessel", quoted_price: 1_450)
    expect { patch booking_path(booking), params: { booking: { origin: "Naboo" }, book: "1" } }.not_to change(Job, :count)
    expect(page.at_css("#booking_quoted_price")["value"]).to eq("1550")
  end

  it "gives Claude a price for a trip", :aggregate_failures do
    create(:job, mass_tonnes: 40, quoted_price: 1_650, promised_at: 1.month.ago)
    ask = ->(**input) { BookingChat::Tools.new(create(:booking, origin: nil, destination: nil)).answer([{ "id" => "a", "name" => "suggest_price", "input" => { "weight_metric_tons" => 40, **input } }]).sole }
    expect(JSON.parse(ask.call("origin" => "Naboo", "destination" => "Kessel")[:content])).to include("suggested_credits" => 1_550, "for_distance_credits" => -100)
    expect(JSON.parse(ask.call("origin" => "Naboo")[:content])).to include("suggested_credits" => 1_650, "for_distance_credits" => "not counted")
    expect(ask.call("origin" => "Earth", "destination" => "Kessel")).to include(is_error: true, content: "We don't serve Earth.")
  end

  it "tells Claude nothing about the trip until both ends are known" do
    expect(BookingChat::Prompt.facts(create(:booking, origin: "Naboo", destination: nil))[:trip]).to be_nil
  end

  it "draws the star map, open until the table is used", :aggregate_failures do
    get destinations_path
    map = page.at_css("#star-map")
    expect(map.key?("open")).to be(true)
    expect(map.css("line").size).to eq(2)
    expect(map.css("svg a").to_h { |link| [link.text.strip, link["href"]] })
      .to eq("Kessel" => "/destinations/kessel", "Naboo" => "/destinations/naboo", "Scarif" => "/destinations/scarif")

    get destinations_path(q: { s: "name desc" })
    expect(page.at_css("#star-map").key?("open")).to be(false)
  end

  it "lists the nearby systems on a system's page" do
    get "/destinations/naboo?tab=nearest"
    rows = page.css("#nearest tbody tr").map { |row| row.css("td").map { |cell| cell.text.strip } }
    expect(rows).to eq([["Scarif", "10,000", "2.4 days", "Direct"], ["Kessel", "30,000", "3.2 days", "Scarif"]])
  end
end
