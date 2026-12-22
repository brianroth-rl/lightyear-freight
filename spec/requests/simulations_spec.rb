require "rails_helper"

RSpec.describe "The simulation's switch" do
  include ActiveJob::TestHelper

  before { travel_to(Time.utc(2026, 12, 19, 9)) }

  def shown
    get root_path
    Nokogiri::HTML(response.body).at_css("#simulation").text.squish
  end

  it "starts off, and says what the last run did", :aggregate_failures do
    expect(shown).to eq("Simulation: off. Switch on")
    patch simulation_path, params: { enabled: "1" }
    expect(shown).to eq("Simulation: on. It runs every hour, on the hour. Switch off")

    create(:job, planned_pickup_at: 10.minutes.from_now, travel_hours: 72)
    travel_to(1.hour.from_now)
    RuleChecksJob.perform_now("schedule")
    travel_to(12.minutes.from_now)
    expect(shown).to eq("Simulation: ran 12 minutes ago. 1 pickup. Switch off")
    travel_to(3.hours.from_now)
    expect(shown).to include("It should run every hour.")

    patch simulation_path, params: { enabled: "0" }
    expect(shown).to eq("Simulation: off. Switch on")
  end

  it "counts the new jobs" do
    Simulation.current.update!(enabled: true, switched_on_at: 1.day.ago, simulated_through: 1.minute.ago, new_jobs: 2, deliveries: 1)
    expect(shown).to include("1 delivery, 2 new jobs.")
  end

  it "keeps its place if it is switched on twice" do
    2.times do
      patch simulation_path, params: { enabled: "1" }
      travel_to(1.hour.from_now)
    end
    expect(Simulation.current.simulated_through).to eq(2.hours.ago)
  end

  it "moves on before the rules and reminders look, but not after a change", :aggregate_failures do
    Simulation.current.switch_on
    job = create(:job, planned_pickup_at: 10.minutes.from_now, travel_hours: 72)
    travel_to(30.minutes.from_now)
    RuleChecksJob.perform_now("change")
    expect(job.reload).to be_scheduled
    expect { RuleChecksJob.perform_now("startup") }.to have_enqueued_job(PaymentRemindersJob).once.and change(RuleRun, :count).by(1)
    expect(job.reload).to be_in_transit
  end
end
