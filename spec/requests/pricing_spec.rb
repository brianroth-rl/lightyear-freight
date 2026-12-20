require "rails_helper"

RSpec.describe "Pricing" do
  let(:goats) { create(:customer, name: "Space Goat Dairy") }

  # hours is from arriving to delivering, and the first is normal unloading.
  def deliver(customer, hours:, destination: "Vega", cause: nil)
    delivered_at = 30.days.ago
    job = create(:job, :delivered, customer:, destination:, picked_up_at: 40.days.ago, promised_at: delivered_at, delivered_at:)
    create(:job_event, job:, kind: :arrived, occurred_at: delivered_at - hours.hours)
    create(:invoice_line, invoice: create(:invoice, job:, issued_on: 20.days.ago, due_on: Date.current), amount: 2_000)
    create(:job_label, job:, events: [{ what: "waiting", cause:, quantity: (hours - 1).round(1), quote: "x", problem: nil }]) if cause
    job
  end

  describe "the overview" do
    it "lists customers that stand out, and links to each", :aggregate_failures do
      10.times { deliver(goats, hours: 2.9, cause: "customer") }
      10.times { deliver(create(:customer), hours: 1) }

      get pricing_path

      expect(response.body).to include("Space Goat Dairy", "Stands out", money("1,900"), "9.5%", customer_pricing_path(goats))
      expect(response.body).not_to include("Moon Cheese Wholesale")
    end

    it "copes with no jobs at all", :aggregate_failures do
      get pricing_path

      expect(response.body).to include("No customer stands out.", "Nothing has been delivered")
    end

    it "says when a costly destination is mostly one customer" do
      10.times { deliver(goats, hours: 3, destination: "Altair", cause: "station") }
      10.times { deliver(create(:customer), hours: 1) }

      get pricing_path

      expect(response.body).to include("Mostly one customer", money("2,000"))
    end
  end

  describe "a customer's review" do
    it "shows the figures, the reasons and the jobs behind them", :aggregate_failures do
      jobs = Array.new(10) { deliver(goats, hours: 2.9, cause: "customer") }
      10.times { deliver(create(:customer), hours: 1) }

      get customer_pricing_path(goats)

      expect(response.body).to include("Stands out", "An increase of <strong>9.5%</strong>", "#{money('1,900')} (9.5%)", "#{money('0')} (No jobs)", "Waiting (1.9 hours, caused by the customer)")
      expect(response.body).to include(*jobs.map(&:reference))
      expect(response.body).not_to include("Too few other customers")
    end

    it "tells us to fix our billing first" do
      10.times { deliver(goats, hours: 6, cause: "station") }
      10.times { deliver(create(:customer), hours: 1) }

      get customer_pricing_path(goats)

      expect(response.body).to include("Fix our billing", "Bill them properly first", money("4,500"))
    end

    it "works for a customer with no jobs", :aggregate_failures do
      get customer_pricing_path(goats)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Not flagged")
    end
  end

  describe "the Label notes button" do
    before { create(:note, job: create(:job, :delivered)) }

    it "shows how many jobs are waiting, then labels them once however often it is clicked", :aggregate_failures do
      get pricing_path
      expect(response.body).to include("1 job has new or changed notes")

      expect { 2.times { post label_runs_path } }.to have_enqueued_job(LabelNotesJob).once
      follow_redirect!
      expect(response.body).to include("0 of 1 job done", "http-equiv=\"refresh\"")
    end

    it "can be used again after a run that failed or got stuck", :aggregate_failures do
      create(:label_run, status: :failed, error: "LF-1: Overloaded")
      get pricing_path
      expect(response.body).to include("LF-1: Overloaded")

      create(:label_run, status: :running, updated_at: 10.minutes.ago)
      get pricing_path
      expect(response.body).to include("It stopped before the end.")
      expect { post label_runs_path }.to change(LabelRun, :count).by(1)
    end

    it "does nothing when every job is labelled", :aggregate_failures do
      create(:job_label, job: Job.last)

      expect { post label_runs_path }.not_to change(LabelRun, :count)
      follow_redirect!
      expect(response.body).to include("Every job with notes is already labelled.")
    end
  end
end
