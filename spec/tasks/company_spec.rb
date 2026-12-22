require "rails_helper"
require "rake"
require Rails.root.join("db/seeds/replacement")

RSpec.describe "rake company:replace" do
  before { Rails.application.load_tasks unless Rake::Task.task_defined?("company:replace") }

  let!(:booking) do
    %w[Naboo Kessel].each { |name| create(:destination, name:) }
    create(:booking, origin: "Naboo", destination: "Kessel")
  end
  let!(:job) { create(:job, reference: "LF-1012", customer: create(:customer, name: "Meteor Muffins")) }
  let!(:charge) { create(:system_charge) }

  def run_task(confirm: nil)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("CONFIRM").and_return(confirm)
    Rake::Task["company:replace"].tap(&:reenable).invoke
  end

  it "changes nothing without being confirmed", :aggregate_failures do
    expect { run_task }.to raise_error(SystemExit).and output(/deletes \d+ jobs .* CONFIRM=replace/).to_stderr
    expect(Account.exists?(name: "Meteor Muffins")).to be(true)
  end

  it "replaces customers, jobs and everything about them, and keeps the rest", :aggregate_failures do
    pilot = create(:pilot, name: "Panaka", phone: "555-9999")
    seller = create(:account, name: "Fabritech", home_system: "Corellia", contact_name: "Mine")
    create(:note, job:)
    create(:issue, job:)
    create(:review, job:)
    AutoReviewSetting.create!(enabled: true, daily_limit_usd: 0.5) if AutoReviewSetting.none?
    settings = AutoReviewSetting.all.map(&:attributes)

    expect { run_task(confirm: "replace") }.to output(/now has 40 accounts, 1185 jobs/).to_stdout

    expect(Account.where(name: ["Meteor Muffins", booking.seller.name])).to be_empty
    expect(Job.find_by!(reference: "LF-1012").customer.name).to eq("Hutt Clan")
    expect([Booking.count, Review.count]).to eq([0, 0])
    expect(pilot.reload.phone).to eq("555-9999")
    expect(seller.reload).to have_attributes(contact_name: "Mine")
    expect([charge.reload.amount, AutoReviewSetting.all.map(&:attributes)]).to eq([charge.amount, settings])
    expect(Issue.open.count).to be_positive
    expect(PaymentReminder.count).to eq(Invoice.overdue.count)
  end

  it "changes nothing if it fails halfway", :aggregate_failures do
    allow(StarMap).to receive(:new).and_raise("no map")

    expect { run_task(confirm: "replace") }.to raise_error("no map")
    expect([Job.exists?(job.id), Booking.exists?(booking.id)]).to eq([true, true])
  end
end
