require "rails_helper"

RSpec.describe "Changing a job's pilot" do
  let(:busy) { create(:pilot, name: "Kare Kun") }
  let!(:free) { create(:pilot, name: "Ric Olie", licence: "Light freight") }
  let(:job) { create(:job, pilot: busy, reference: "LF-50") }

  def page = Nokogiri::HTML(response.body)
  def buttons = page.css("nav[aria-label='Next steps'] a").map(&:text)

  it "says why a job can't be picked up, and offers another pilot", :aggregate_failures do
    get job_path(job)
    expect(buttons).to eq(["Pick up", "Cancel job", "Change pilot"])
    expect(page.at_css("#pilot-busy")).to be_nil

    %w[LF-60 LF-61].each { |reference| create(:job, :in_transit, pilot: busy, reference:) }
    get job_path(job)
    expect(buttons).to eq(["Cancel job", "Change pilot"])
    expect(page.at_css("#pilot-busy").text.squish).to include("Kare Kun can't pick this up yet", "LF-60 and LF-61. Wait until those are delivered")
    expect(page.css("#pilot-busy a").pluck("href")).to eq(["/jobs/LF-60", "/jobs/LF-61"])

    get job_path("LF-60")
    expect(page.at_css("#pilot-busy")).to be_nil
    expect(buttons).not_to include("Change pilot")
  end

  it "refuses a pickup sent from a page that is out of date", :aggregate_failures do
    create(:job, :in_transit, pilot: busy, reference: "LF-60")
    post job_steps_path(job), params: { name: "pick_up", step: { occurred_at: Time.current.to_s }, note: { source: "pilot", author_name: "Kare", body: "" } }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Kare Kun is already carrying LF-60")
  end

  it "lists the other active pilots with what they are doing" do
    create(:pilot, name: "Away", status: :on_leave)
    flying = create(:pilot, name: "Panaka")
    create(:job, :in_transit, pilot: flying)
    2.times { create(:job, pilot: flying) }
    get edit_job_pilot_path(job)
    expect(page.css("select[name=pilot_id] option").map(&:text)).to match(
      ["Choose a pilot", /\APanaka: could deliver .*, coming from Sirius B, flying now, 2 scheduled\z/, /\ARic Olie: could deliver .*, Light freight up to 250 metric tons, not flying\z/]
    )
  end

  it "changes the pilot and leaves a note that Claude doesn't read", :aggregate_failures do
    expect { patch job_pilot_path(job), params: { pilot_id: free.id } }.to have_enqueued_job(RuleChecksJob).once
    expect(response).to redirect_to(job_path(job))
    expect(job.reload.pilot).to eq(free)
    expect(job.notes.sole).to have_attributes(source: "system_note", author_name: "System", body: "Pilot changed from Kare Kun to Ric Olie")
    expect(job.notes.written).to be_empty
  end

  it "refuses no pilot, the same one or one who is away", :aggregate_failures do
    away = create(:pilot, status: :grounded)
    ["", busy.id, away.id].each do |pilot_id|
      patch job_pilot_path(job), params: { pilot_id: }
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("Choose a different pilot who is active.")
    end
    expect(job.reload.pilot).to eq(busy)
    expect(job.notes).to be_empty
  end

  it "offers only pilots whose license covers the load", :aggregate_failures do
    job.update!(mass_tonnes: 251)
    get edit_job_pilot_path(job)
    expect(page.at_css("select[name=pilot_id]")).to be_nil
    expect(response.body).to include("No other active pilot has a license that covers 251 metric tons.")
    patch job_pilot_path(job), params: { pilot_id: free.id }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(page.at_css("[role=alert]").text).to include("license doesn't cover 251 metric tons")
    expect(job.reload.pilot).to eq(busy)

    create(:pilot, name: "Borvo", licence: "Heavy freight")
    get edit_job_pilot_path(job)
    expect(page.css("select[name=pilot_id] option").map(&:text)).to match(["Choose a pilot", /\ABorvo: could deliver .*, Heavy freight of any weight, not flying\z/])
  end

  it "leaves a job alone once it has been picked up", :aggregate_failures do
    job.update!(status: :in_transit, picked_up_at: 1.hour.ago)
    get edit_job_pilot_path(job)
    expect(response).to redirect_to(job_path(job))
    patch job_pilot_path(job), params: { pilot_id: free.id }
    expect(flash[:alert]).to include("only be changed while a job is scheduled")
    expect(job.reload.pilot).to eq(busy)
    expect(job.change_pilot(free)).to eq(:started)
  end
end
