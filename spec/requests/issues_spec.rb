require "rails_helper"

RSpec.describe "Issues" do
  let(:job) { create(:job, :delivered, quoted_price: 3_210) }
  let(:issue) { job.issues.create!(kind: :missing_invoice, evidence: "Never invoiced.", amount: 3_210, arose_at: 1.day.ago) }

  describe "GET /" do
    it "ranks open issues, largest amount first", :aggregate_failures do
      issue
      create(:issue, kind: :overdue_invoice, amount: 9_000)
      create(:issue, evidence: "Still in transit.")

      get root_path

      expect(assigns(:issues).map(&:amount)).to eq([9_000, 3_210, nil])
      expect(response.body).to include(money("12,210"), "Never invoiced.", "Still in transit.")
    end

    it "puts jobs at risk first, soonest first, and offers another pilot", :aggregate_failures do
      issue
      later = create(:issue, kind: :at_risk, arose_at: 2.days.from_now)
      soon = create(:issue, kind: :at_risk, arose_at: 1.day.from_now, job: create(:job, :in_transit))
      get root_path
      expect(assigns(:issues)).to eq([soon, later, issue])
      expect(Nokogiri::HTML(response.body).css("dl > div").last.text.squish).to eq("Jobs at risk 2")

      get issue_path(later)
      expect(response.body).to include("Change pilot", edit_job_pilot_path(later.job))
      get issue_path(soon)
      expect(response.body).not_to include("Change pilot")
    end

    it "shows only one kind when its tile is chosen, and everything when it is chosen again", :aggregate_failures do
      issue
      late = create(:issue)
      get root_path
      tile = ->(label) { Nokogiri::HTML(response.body).css("dl a").find { |link| link.text == label } }
      get tile.call("Late deliveries")["href"]
      expect(assigns(:issues)).to eq([late])
      expect(response.body).to include("Showing only late deliveries.")
      expect(tile.call("Late deliveries")["aria-current"]).to eq("true")
      expect(tile.call("Late deliveries")["href"]).to eq(root_path)

      get tile.call("Recoverable revenue")["href"]
      expect(assigns(:issues)).to eq([issue])
      get root_path(kind: "nonsense")
      expect(assigns(:issues)).to contain_exactly(issue, late)
    end

    it "keeps to that kind while deciding on each one", :aggregate_failures do
      late = create(:issue)
      get root_path(kind: "late_job")
      get Nokogiri::HTML(response.body).at_css("tbody a.btn")["href"]
      expect(Nokogiri::HTML(response.body).css("form input[name=kind]").pluck("value")).to eq(%w[late_job late_job])
      patch issue_path(late), params: { kind: "late_job", issue: { status: "accepted" } }
      expect(response).to redirect_to(root_path(kind: "late_job"))
      follow_redirect!
      expect(response.body).to include("No open issues of this kind.")
    end

    it "doesn't run the rules by itself" do
      job

      expect { get root_path }.not_to change(Issue, :count)
    end

    it "asks you to run the rules if they never have been", :aggregate_failures do
      get root_path

      expect(response.body).to include("Rules not run yet", "Run the rules to look for problems")
    end

    it "says so when the rules found nothing to do", :aggregate_failures do
      RuleRun.create!(opened_count: 0, resolved_count: 0, created_at: 3.hours.ago)

      get root_path

      expect(response.body).to include("Nothing needs your attention", "Rules last run about 3 hours ago", "Is the sidekiq-worker container running?")

      RuleRun.create!(opened_count: 0, resolved_count: 0, started_by: :schedule, created_at: 5.minutes.ago)
      get root_path
      expect(response.body).to include("Rules last run 5 minutes ago, on schedule", "They run every hour")
      expect(response.body).not_to include("container running?")
    end

    it "keeps decided issues off the list, but lets you look them up", :aggregate_failures do
      issue.accepted!

      get root_path
      expect(assigns(:issues)).to be_empty

      get root_path(status: "accepted")
      expect(assigns(:issues)).to contain_exactly(issue)
    end

    it "shows 10 issues to a page" do
      create_list(:issue, 11)

      get root_path

      expect(assigns(:issues).size).to eq(10)
    end
  end

  describe "GET /issues/:id" do
    it "shows the evidence and amount" do
      get issue_path(issue)

      expect(response.body).to include("Never invoiced.", money("3,210"), job.reference)
    end
  end

  describe "PATCH /issues/:id" do
    it "accepts an issue without touching the job or creating an invoice", :aggregate_failures do
      expect { patch issue_path(issue), params: { issue: { status: "accepted" } } }.not_to change(Invoice, :count)

      expect(response).to redirect_to(root_path)
      expect(issue.reload).to be_accepted
    end

    it "dismisses an issue with a reason" do
      patch issue_path(issue), params: { issue: { status: "dismissed", dismissal_reason: "Paid in cheese." } }

      expect(issue.reload).to have_attributes(status: "dismissed", dismissal_reason: "Paid in cheese.")
    end

    it "won't dismiss an issue without a reason, and lets you try again", :aggregate_failures do
      patch issue_path(issue), params: { issue: { status: "dismissed", dismissal_reason: " " } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Dismissal reason can&#39;t be blank", "Dismiss")
      expect(issue.reload).to be_open
    end

    it "reopens an issue" do
      issue.accepted!
      patch issue_path(issue), params: { issue: { status: "open" } }

      expect(issue.reload).to be_open
    end

    it "only accepts decisions a manager can make", :aggregate_failures do
      %w[resolved vaporised].each do |status|
        patch issue_path(issue), params: { issue: { status: } }
        expect(response).to have_http_status(:unprocessable_content)
      end
      expect(issue.reload).to be_open
    end
  end

  it "lists a job's issues on the job page" do
    get job_path(issue.job)

    expect(response.body).to include("Never invoiced.", issue_path(issue))
  end
end
