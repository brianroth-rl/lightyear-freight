require "rails_helper"

RSpec.describe Drafting::InventedEvent do
  let(:now) { Time.utc(2026, 12, 22, 12) }
  let(:job) { create(:job, :in_transit, origin: "Naboo", destination: "Kessel", picked_up_at: 4.days.ago) }

  before { travel_to(now) }

  def invented(step: nil, source: "pilot", times: 400)
    note = step&.note || job.notes.new(source:)
    note.source = source
    random = Random.new(1)
    Array.new(times) { described_class.new(note, step:, random:).call }
  end

  # A trip of 60 hours takes at least 48.
  def could_have_arrived(hours_ago)
    job.update!(travel_hours: 60, picked_up_at: (48 + hours_ago).hours.ago)
  end

  it "makes up something to bill 3 times in 10, and other trouble 2 times in 10", :aggregate_failures do
    billable = described_class::EVENTS["billable"].map { |event| Regexp.new("\\A#{Regexp.escape(event['fact']).gsub(/%\\\{\w+\\\}/, '.+')}\\z") }
    facts = invented(times: 2_000)
    to_bill, rest = facts.compact.partition { |fact| billable.any? { |pattern| fact.match?(pattern) } }
    expect(to_bill.size).to be_between(520, 680)
    expect(rest.size).to be_between(330, 470)
  end

  it "keeps waits within the time since the flight, or the last thing recorded", :aggregate_failures do
    could_have_arrived(5)
    waits = invented(step: JobStep.new(job, "deliver")).compact.filter_map { |fact| fact[/waiting (\d+) hours/, 1]&.to_i }
    expect(waits.uniq).to contain_exactly(3, 4, 5)

    create(:note, job:, recorded_at: 2.hours.ago)
    facts = invented(step: JobStep.new(job.reload, "deliver")).compact
    expect(facts.join).not_to match(/waiting \d+ hours|second trip|came back later/)
    expect(facts.join).to include("waited one hour", "credits")
  end

  it "only holds cargo for days, or tries twice, when there was time to", :aggregate_failures do
    could_have_arrived(80)
    facts = invented(step: JobStep.new(job, "deliver"), source: "dispatcher").compact.join(" ")
    expect(facts).to include("second trip")
    expect(facts.scan(/for (\d) days/).flatten.uniq).to contain_exactly("2", "3")
  end

  it "always has a reason for a delay or a cancellation", :aggregate_failures do
    Note.written_sources.each { |source| expect(invented(step: JobStep.new(job, "delay"), source:)).to all(be_present) }
    expect(invented(step: JobStep.new(job, "delay")).join).not_to include("angry")
    scheduled = create(:job)
    expect(invented(step: JobStep.new(scheduled, "cancel"), source: "dispatcher")).to all(match(/cancelled/))
  end

  it "has something for every moment and every kind of note", :aggregate_failures do
    events = described_class::EVENTS.values.flatten
    %w[scheduled pick_up flying delay deliver delivered cancel].each { |moment| expect(events.any? { |event| event["at"].include?(moment) }).to be(true), moment }
    expect(events.flat_map { |event| event["from"].to_a }.uniq - Note.written_sources).to be_empty
    events.each { |event| expect(event["fact"]).not_to match(/bill|charge the customer|invoice/i) }
    Note.written_sources.each { |source| expect(invented(source:).join).not_to include("%{") }
  end
end
