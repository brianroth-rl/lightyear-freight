require "rails_helper"

RSpec.describe "Job steps" do
  let(:job) { create(:job, destination: "Kessel") }

  def submit(name, at: Time.current, note: {}, **extra)
    post job_steps_path(job), params: {
      name:, step: { occurred_at: at.strftime("%Y-%m-%dT%H:%M") }, note: { source: "pilot", author_name: "Ric Olie", body: "" }.merge(note), **extra
    }
  end

  it "offers only the steps that come next", :aggregate_failures do
    buttons = lambda do |shown|
      get job_path(shown)
      Nokogiri::HTML(response.body).css("nav[aria-label='Next steps'] a").map(&:text)
    end

    expect(buttons.call(job)).to eq(["Pick up", "Cancel job", "Change pilot"])
    expect(buttons.call(create(:job, :in_transit))).to eq(["Arrive", "Report a delay"])
    expect(buttons.call(create(:job, :delivered))).to be_empty
    expect(buttons.call(create(:job, status: :cancelled))).to be_empty
  end

  it "shows a form with the time filled in, then records the step", :aggregate_failures do
    get new_job_step_path(job, name: "pick_up")
    picker = Nokogiri::HTML(response.body).at_css("input[type='datetime-local']")
    expect(Time.zone.parse(picker["value"])).to be_within(2.minutes).of(Time.current)

    submit("pick_up", at: 1.hour.ago, note: { body: "Loaded and away." })
    expect(response).to redirect_to(job_path(job))
    expect(job.reload).to be_in_transit
    expect(job.notes.sole).to have_attributes(body: "Loaded and away.", author_name: "Ric Olie")
  end

  it "says which invoice a delivery created", :aggregate_failures do
    flying = create(:job, :in_transit, reference: "LF-88", quoted_price: 2_300)
    create(:job_event, job: flying, occurred_at: 2.hours.ago)
    get new_job_step_path(flying, name: "deliver")
    expect(response.body).to include("This also creates the invoice", money("2,300"), "due in 30 days")

    post job_steps_path(flying), params: { name: "deliver", step: { occurred_at: 1.hour.ago.to_s }, note: { source: "pilot", author_name: "Rey", body: "" } }
    follow_redirect!
    expect(Nokogiri::HTML(response.body).at_css("[role=status]").text).to eq("Delivered and signed for. Invoice INV-88 created.")
    get job_path(flying, tab: "invoice")
    expect(response.body).to include("Freight, Vega to Sirius B")
  end

  it "runs the rules after a step that can change what they find, and not otherwise", :aggregate_failures do
    expect { submit("pick_up", at: 2.days.from_now) }.not_to have_enqueued_job(RuleChecksJob)
    expect { submit("pick_up", at: 3.hours.ago) }.to have_enqueued_job(RuleChecksJob).with("change").once
    expect { submit("delay", at: 150.minutes.ago, note: { body: "Asteroids." }) }.not_to have_enqueued_job(RuleChecksJob)
    expect(job.events.delayed.count).to eq(1)
    expect { submit("arrive", at: 2.hours.ago) }.to have_enqueued_job(RuleChecksJob).with("change").once
    expect { submit("deliver", at: 1.hour.ago) }.to have_enqueued_job(RuleChecksJob).with("change").once
  end

  it "explains a problem and keeps what was typed", :aggregate_failures do
    submit("pick_up", at: 2.days.from_now, note: { body: "From the future." })

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("The time can&#39;t be in the future", "From the future.")
    expect(job.reload).to be_scheduled
  end

  it "goes back to the job when the step doesn't apply or exist", :aggregate_failures do
    ["deliver", "teleport", nil].each do |name|
      get new_job_step_path(job, name:)
      expect(response).to redirect_to(job_path(job))
    end
    submit("deliver")
    expect(response).to redirect_to(job_path(job))
    expect(job.reload).to be_scheduled
  end

  describe "drafting the note with Claude" do
    it "fills in the note and saves nothing", :aggregate_failures do
      create(:note, job:, body: "The goat bites.")
      request = stub_claude(text: { note: "Storm out by <b>Kessel</b>." }.to_json)
                .with { |sent| sent.body.include?("ion storm") && sent.body.include?("Loaded at") && sent.body.include?("The goat bites.") && sent.body.include?("mass_metric_tons") }
      at = 3.hours.ago

      expect { submit("pick_up", at:, note: { body: "ion storm" }, draft: "1") }.not_to change(Note, :count)

      expect(request).to have_been_requested.once
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("textarea").text.strip).to eq("Storm out by <b>Kessel</b>.")
      expect(page.at_css("input[type='datetime-local']")["value"]).to eq(at.strftime("%Y-%m-%dT%H:%M"))
      expect(response.body).to include("Claude wrote this draft for $0.0140")
      expect(job.reload).to be_scheduled
    end

    it "replaces only the note's fields when there is JavaScript", :aggregate_failures do
      stub_claude_stream([{ type: "text", text: { note: "Loaded." }.to_json }])
      post job_steps_path(job), params: { name: "pick_up", step: { occurred_at: 1.hour.ago }, note: { source: "pilot", body: "" }, draft: "1", draft_token: "c" * 32 }, as: :turbo_stream
      expect(response.body).to include('target="draft_fields"', "Loaded.", 'name="note[body]"')
      expect(response.body).not_to include("occurred_at")
    end

    it "says what went wrong and keeps what was typed", :aggregate_failures do
      stub_claude_error(500, "Overloaded")
      submit("cancel", note: { source: "dispatcher", body: "Changed their mind" }, draft: "1")

      expect(response.body).to include("Claude returned an error (500)", "Changed their mind")
      expect(job.reload).to be_scheduled
    end
  end
end
