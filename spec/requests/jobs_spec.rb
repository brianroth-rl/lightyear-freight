require "rails_helper"

RSpec.describe "Jobs" do
  describe "GET /jobs" do
    let!(:scheduled) { create(:job, cargo: "Garden gnomes") }
    let!(:delivered) { create(:job, :delivered, cargo: "Infinite spoons") }

    it "opens on the jobs scheduled or in transit, soonest promised first", :aggregate_failures do
      flying = create(:job, :in_transit, promised_at: scheduled.promised_at - 1.hour)
      create(:job, status: :cancelled)
      get jobs_path

      expect(assigns(:jobs)).to eq([flying, scheduled])
      expect(Nokogiri::HTML(response.body).at_css("nav [aria-current=page].tab").text).to eq("Current")
    end

    it "lists every job when asked" do
      get jobs_path(status: "all")

      expect(assigns(:jobs)).to contain_exactly(scheduled, delivered)
    end

    it "offers to look in every job when a search finds no current ones", :aggregate_failures do
      get jobs_path(q: { reference_or_cargo_or_customer_name_or_pilot_name_cont: "spoons" })
      link = Nokogiri::HTML(response.body).css("a").find { |found| found.text == "Look in every job" }
      get link["href"]
      expect(assigns(:jobs)).to eq([delivered])
    end

    it "filters by status" do
      get jobs_path(status: "delivered")

      expect(response.body).to include("Infinite spoons")
      expect(response.body).not_to include("Garden gnomes")
    end

    it "ignores a status that doesn't exist" do
      get jobs_path(status: "vaporised")

      expect(response).to have_http_status(:ok)
      expect(assigns(:jobs)).to eq([scheduled])
    end

    it "splits long lists into pages" do
      create_list(:job, 10)

      get jobs_path(status: "all", page: 2)

      expect(assigns(:jobs)).to contain_exactly(scheduled, delivered)
    end
  end

  describe "GET /jobs/:reference" do
    it "shows the notes and timeline in order, and the invoice", :aggregate_failures do
      job = create(:job, :delivered)
      create(:note, job:, body: "The goat is fine.")
      job.events.create!(kind: :arrived, description: "Arrived at Sirius B", occurred_at: 2.days.ago)
      create(:invoice_line, invoice: create(:invoice, job:), amount: 1_234)

      get job_path(job)

      items = Nokogiri::HTML(response.body).css("#notes li").map { |item| item.text.squish }
      expect(items).to match([/Arrived at Sirius B/, /The goat is fine\./])
      expect(response.body).to include("Invoice (1,234)")
      get job_path(job, tab: "invoice")
      expect(response.body).to include(money("1,234"))
    end

    it "shows a job that has nothing on it yet", :aggregate_failures do
      job = create(:job)
      get job_path(job)
      expect(response.body).to include("Not started, and nobody has written anything")
      expect(Nokogiri::HTML(response.body).css("dt").map(&:text)).not_to include("Picked up", "Delivered", "Quantity")

      get job_path(job, tab: "invoice")
      expect(response.body).to include("Invoice so far", "created when the job is delivered")
      get job_path(job, tab: "reviews")
      expect(response.body).to include("There are no notes to read yet.")
    end

    it "says when a job being flown should arrive, and opens on its activity", :aggregate_failures do
      job = create(:job, :in_transit, picked_up_at: 1.day.ago, travel_hours: 72, promised_at: 1.day.from_now)
      get job_path(job, tab: "nonsense")
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("#details [aria-current=page]").text).to eq("Activity")
      expected = page.css("dt").find { |term| term.text == "Delivery expected" }.next_element
      expect(expected.text).to eq(2.days.from_now.strftime("%-d %b %Y, %H:%M"))
      expect(expected.at_css(".text-warning")).to be_present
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
end
