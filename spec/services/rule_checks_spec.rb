require "rails_helper"

RSpec.describe RuleChecks do
  subject(:run) { described_class.new.call }

  let(:now) { Time.zone.local(2026, 12, 10, 12) }

  # Delivered on time and invoiced, so nothing is wrong unless a test changes it.
  def invoiced_job(due_on: Date.current, paid_on: nil, **attributes)
    create(:job, :delivered, **attributes).tap do |job|
      create(:invoice_line, amount: 1_500, invoice: create(:invoice, job:, number: "INV-#{job.id}", due_on:, paid_on:))
    end
  end

  before { travel_to(now) }

  it "finds nothing wrong with a job delivered exactly on time, with an invoice due today" do
    invoiced_job(promised_at: now - 2.days, delivered_at: now - 2.days)

    expect { run }.not_to change(Issue, :count)
  end

  it "ignores cancelled jobs and jobs that aren't due yet" do
    create(:job, status: :cancelled, promised_at: now - 1.week)
    create(:job, :in_transit, picked_up_at: now - 4.days, promised_at: now + 13.hours)

    expect { run }.not_to change(Issue, :count)
  end

  it "reports a job delivered late" do
    invoiced_job(promised_at: now - 3.days, delivered_at: now - 2.days)
    run

    expect(Issue.sole).to have_attributes(
      kind: "late_job", amount: nil, arose_at: now - 3.days,
      evidence: "Promised for 7 Dec 2026, delivered 8 Dec 2026."
    )
  end

  it "reports a job still in transit past its promised time" do
    create(:job, :in_transit, promised_at: now - 1.second)
    run

    expect(Issue.sole).to have_attributes(kind: "late_job", evidence: "Promised for 10 Dec 2026, still in transit.")
  end

  it "reports an invoice the day after it was due, for its full amount" do
    job = invoiced_job(due_on: Date.yesterday)
    create(:invoice_line, invoice: job.invoice, charge_type: :storage, amount: 75)
    run

    expect(Issue.sole).to have_attributes(
      kind: "overdue_invoice", amount: 1_575,
      evidence: "#{job.invoice.number} was due on 9 Dec 2026 and hasn't been paid."
    )
  end

  it "reports a delivered job with no invoice, for its quoted price" do
    create(:job, :delivered, quoted_price: 2_000)
    run

    expect(Issue.sole).to have_attributes(kind: "missing_invoice", amount: 2_000)
  end

  it "reports each problem when a job has more than one" do
    create(:job, :delivered, promised_at: now - 3.days)
    run

    expect(Issue.pluck(:kind)).to contain_exactly("late_job", "missing_invoice")
  end

  describe "running again" do
    let!(:job) { invoiced_job(due_on: Date.yesterday) }

    before { described_class.new.call }

    it "doesn't report the same problem twice", :aggregate_failures do
      expect { run }.not_to change(Issue, :count)
      expect(RuleRun.last).to have_attributes(opened_count: 0, resolved_count: 0)
    end

    it "counts what it opened, resolved and reopened", :aggregate_failures do
      expect(RuleRun.last).to have_attributes(opened_count: 1, resolved_count: 0)

      job.invoice.update!(paid_on: Date.current)
      expect(described_class.new.call).to have_attributes(opened_count: 0, resolved_count: 1)

      job.invoice.update!(paid_on: nil)
      expect(described_class.new.call).to have_attributes(opened_count: 1, resolved_count: 0)
    end

    it "resolves an open issue once the problem has gone, and reopens it if it comes back", :aggregate_failures do
      job.invoice.update!(paid_on: Date.current)
      described_class.new.call
      expect(Issue.sole).to be_resolved

      job.invoice.update!(paid_on: nil)
      described_class.new.call
      expect(Issue.sole).to be_open
    end

    it "leaves the manager's decisions alone, whether or not the problem is still there", :aggregate_failures do
      Issue.sole.update!(status: :dismissed, dismissal_reason: "They pay in cheese.")
      described_class.new.call
      expect(Issue.sole).to be_dismissed

      job.invoice.update!(paid_on: Date.current)
      described_class.new.call
      expect(Issue.sole).to have_attributes(status: "dismissed", dismissal_reason: "They pay in cheese.")
    end

    it "keeps the evidence up to date" do
      late = create(:job, :in_transit, promised_at: now - 1.hour)
      create(:invoice, job: late)
      described_class.new.call
      late.update!(status: :delivered, delivered_at: now)
      described_class.new.call

      expect(late.issues.sole.evidence).to end_with("delivered 10 Dec 2026.")
    end
  end

  it "leaves the issues Claude found alone" do
    issue = create(:issue, kind: :unbilled_charge, charge_type: "storage", job: create(:job))
    run

    expect(issue.reload).to be_open
  end

  it "leaves old late deliveries in the past, but never forgets a job that hasn't arrived", :aggregate_failures do
    invoiced_job(picked_up_at: now - 6.months, promised_at: now - 5.months, delivered_at: now - 5.months + 1.day)
    missing = create(:job, :in_transit, picked_up_at: now - 6.months, promised_at: now - 5.months)
    run

    expect(Issue.sole).to have_attributes(kind: "late_job", job: missing)
  end

  it "runs one at a time, and lets go of the lock even after an error", :aggregate_failures do
    stub_const("RuleChecks::LOCK_WAIT_SECONDS", 0)
    lock = "rule_checks_#{Issue.connection.current_database}"
    other = Mysql2::Client.new(Issue.connection_db_config.configuration_hash.slice(:host, :username, :password))
    other.query("SELECT GET_LOCK('#{lock}', 0)")
    expect { described_class.new.call }.to raise_error("The rules are already running")
    other.query("SELECT RELEASE_LOCK('#{lock}')")

    allow(RuleRun).to receive(:create!).and_raise("Broken")
    expect { described_class.new.call }.to raise_error("Broken")
    expect(other.query("SELECT GET_LOCK('#{lock}', 0) AS free").first["free"]).to eq(1)
    other.close
  end
end
