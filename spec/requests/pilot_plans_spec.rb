require "rails_helper"
require "rake"

RSpec.describe "Pilots' plans on the pages" do
  let(:pilot) { create(:pilot, name: "Ric Olie") }

  before do
    travel_to(Time.utc(2026, 12, 10, 12))
    naboo, endor = { "Naboo" => 0, "Endor" => 740 }.map { |name, map_x| create(:destination, name:, map_x:, map_y: 0) }
    Lane.create!(from: naboo, to: endor)
    create(:job, pilot:, origin: "Naboo", destination: "Endor", status: :delivered, picked_up_at: 4.days.ago, delivered_at: 1.hour.ago)
  end

  def page = Nokogiri::HTML(response.body)

  it "shows the plan on the pilot's page and the job's page", :aggregate_failures do
    job = create(:job, pilot:, reference: "LF-9", origin: "Naboo", destination: "Endor", travel_hours: 96, promised_at: 9.days.from_now)
    get pilot_path(pilot)
    expect(page.at_css("#whereabouts").text).to eq("At Endor since 10 Dec 2026, 11:00.")
    expect(page.text.squish).to include("Next pickup 12 Dec, Naboo", "Plan (1)")
    expect(page.css("#plan li").map { |item| item.text.squish }).to match(
      ["Fly empty from Endor to Naboo, 50,000 light-years", /\ALF-9 Naboo → Endor Pickup 12 Dec 2026, 11:00 Delivery expected 16 Dec 2026, 11:00 Promised 19 Dec 2026, 12:00\z/]
    )
    get job_path(job)
    expect(page.text.squish).to include("Planned pickup 12 Dec 2026, 11:00", "Empty flight first 50,000 light-years from Endor")
    expect(page.at_css("#pilot-away").text.squish).to include("Ric Olie can't be at Naboo before 12 Dec 2026, 11:00")
    expect(page.css("nav[aria-label='Next steps'] a").map(&:text)).to eq(["Cancel job", "Change pilot"])
  end

  it "starts the plan with the job being flown, and marks what will be late", :aggregate_failures do
    create(:job, pilot:, reference: "LF-8", origin: "Endor", destination: "Naboo", status: :in_transit, travel_hours: 96, picked_up_at: Time.current, promised_at: 2.days.from_now)
    get pilot_path(pilot)
    expect(page.at_css("#plan li").text.squish).to match(/\ALF-8 .* Flying now Picked up 10 Dec 2026, 12:00 Delivery expected 14 Dec 2026, 12:00 .* Late\z/)
    expect(page.at_css("#whereabouts").text).to include("Flying LF-8 to Naboo")
    get pilot_path(pilot, q: { status_eq: Job.statuses["in_transit"] })
    expect(page.at_css("#details [aria-current=page]").text).to eq("Jobs")
    expect(assigns(:jobs).map(&:reference)).to eq(["LF-8"])
  end

  it "says when a pilot could deliver a booking, and who would be first", :aggregate_failures do
    create(:pilot, name: "Zev")
    booking = create(:booking, pilot:, origin: "Naboo", destination: "Endor", promised_at: 5.days.from_now)
    patch booking_path(booking), params: { booking: { pilot_id: pilot.id } }, as: :turbo_stream
    expect(Nokogiri::HTML5.fragment(response.body).to_html.squish).to include("Ric Olie comes from Endor, 50,000 light-years away", "too soon", "Zev could deliver it first, by 14 Dec 2026, 12:00")
  end

  it "says so when nobody could deliver a job in time", :aggregate_failures do
    job = create(:job, origin: "Naboo", destination: "Endor", travel_hours: 96, promised_at: 5.days.from_now)
    pilot
    get edit_job_pilot_path(job)
    expect(page.at_css("[data-pilot-list] input:not([disabled])")).to be_nil
    expect(page.text.squish).to include("No other pilot can take this job", "Ric Olie Too late for the promised time Delivery 16 Dec 2026, 12:00")
    patch job_pilot_path(job), params: { pilot_id: pilot.id }
    expect(response.body).to include("That pilot can&#39;t deliver this job in time")
  end

  it "plans only the sample jobs again, once", :aggregate_failures do
    Rails.application.load_tasks unless Rake::Task.task_defined?("jobs:plan_again")
    sample = create(:job, pilot:, cargo: "E-11 blaster rifles", origin: "Naboo", destination: "Endor", travel_hours: 96, promised_at: 2.days.from_now)
    mine = create(:job, pilot:, origin: "Naboo", destination: "Endor", travel_hours: 96, promised_at: 3.days.from_now)
    create(:booking, pilot:, job: mine, status: :booked, origin: "Naboo", destination: "Endor")
    run = -> { Rake::Task["jobs:plan_again"].tap(&:reenable).invoke }
    expect(&run).to output(/Planned 1 jobs again: 0 have another pilot, and 1 a later/).to_stdout
    expect(mine.reload).to have_attributes(promised_at: 3.days.from_now, planned_pickup_at: Time.utc(2026, 12, 12, 12))
    expect(sample.reload).to have_attributes(planned_pickup_at: Time.utc(2026, 12, 18, 12), promised_at: Time.utc(2026, 12, 23, 18))
    expect(&run).to output(/Planned 0 jobs again/).to_stdout
  end
end
