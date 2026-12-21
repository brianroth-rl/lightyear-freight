require "rails_helper"

RSpec.describe RuleChecksJob do
  include ActiveJob::TestHelper

  let(:job) { create(:job, :delivered) }
  let(:note) { { source: "pilot", author_name: "Rey", body: "" } }

  it "runs the rules and records why", :aggregate_failures do
    job
    expect { described_class.perform_now("schedule") }.to change(Issue.open, :count).by(1)
    expect(RuleRun.sole).to have_attributes(started_by: "schedule", opened_count: 1)
  end

  it "catches up at startup only if the rules haven't run lately", :aggregate_failures do
    RuleRun.create!(opened_count: 0, resolved_count: 0, created_at: 61.minutes.ago)
    expect { described_class.perform_now("startup") }.to change(RuleRun, :count).by(1)
    expect { described_class.perform_now("startup") }.not_to change(RuleRun, :count)
    expect { described_class.perform_now("schedule") }.to change(RuleRun, :count).by(1)
  end

  it "clears an issue by itself once the invoice is paid, and reopens it if that is undone", :aggregate_failures do
    invoice = create(:invoice, job:, issued_on: 40.days.ago, due_on: 10.days.ago)
    described_class.perform_now("schedule")
    issue = Issue.overdue_invoice.sole

    perform_enqueued_jobs { patch_invoice(invoice, invoice: { paid_on: Date.current }) }
    expect(issue.reload).to be_resolved
    perform_enqueued_jobs { patch_invoice(invoice, unpaid: "1") }
    expect(issue.reload).to be_open
    expect(RuleRun.last).to be_started_by_change
  end

  def patch_invoice(invoice, **params)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.patch("/invoices/#{invoice.number}", params:)
  end

  it "has a schedule that names real jobs and times" do
    YAML.load_file(Rails.root.join("config/schedule.yml")).each_value do |entry|
      expect(entry.fetch("class").constantize).to be < ApplicationJob
      expect(Fugit::Cron.parse(entry.fetch("cron"))).to be_present
      expect(entry.fetch("args", []) - RuleRun.started_bies.keys).to be_empty
    end
  end
end
