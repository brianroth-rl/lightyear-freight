require "rails_helper"

RSpec.describe "Jobs" do
  describe "GET /jobs" do
    let!(:scheduled) { create(:job, cargo: "Garden gnomes") }
    let!(:delivered) { create(:job, :delivered, cargo: "Infinite spoons") }

    it "lists every job" do
      get jobs_path

      expect(response.body).to include("Garden gnomes", "Infinite spoons")
    end

    it "filters by status" do
      get jobs_path(status: "delivered")

      expect(response.body).to include("Infinite spoons")
      expect(response.body).not_to include("Garden gnomes")
    end

    it "ignores a status that doesn't exist" do
      get jobs_path(status: "vaporised")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Garden gnomes", "Infinite spoons")
    end

    it "splits long lists into pages" do
      create_list(:job, 10)

      get jobs_path(page: 2)

      expect(assigns(:jobs)).to contain_exactly(scheduled, delivered)
    end
  end

  describe "GET /jobs/:reference" do
    it "shows the notes, timeline and invoice" do
      job = create(:job, :delivered)
      create(:note, job:, body: "The goat is fine.")
      job.events.create!(kind: :arrived, description: "Arrived at Sirius B", occurred_at: 2.days.ago)
      create(:invoice_line, invoice: create(:invoice, job:), amount: 1_234)

      get job_path(job)

      expect(response.body).to include("The goat is fine.", "Arrived at Sirius B", money("1,234"))
    end

    it "shows a job that has nothing on it yet" do
      get job_path(create(:job))

      expect(response.body).to include("Nobody has written anything", "Not started", "Invoice so far", "created when the job is delivered")
    end

    it "escapes HTML in notes" do
      note = create(:note, body: "<script>alert('pirates')</script>")

      get job_path(note.job)

      expect(response.body).not_to include("<script>alert")
    end

    it "is not found for an unknown reference" do
      get job_path("LF-0")

      expect(response).to have_http_status(:not_found)
    end
  end

  it "shows what the notes say happened, and when that is out of date", :aggregate_failures do
    job = create(:note, job: create(:job, :delivered), body: "Two hours <b>counting</b>.").job
    create(:job_label, job:, events: [
             { what: "waiting", cause: "customer", quantity: 1.75, quote: "Two hours <b>counting</b>.", problem: nil },
             { what: "storage", cause: "us", quantity: 1, quote: "Made up.", problem: "The quote isn't in the note." }
           ])

    get job_path(job)
    expect(response.body).to include("1.75 hours, caused by the customer", "1 day, caused by us", "Rejected", "&lt;b&gt;counting")
    expect(response.body).not_to include("have changed since")

    create(:note, job:)
    get job_path(job)
    expect(response.body).to include("have changed since")
  end
end
