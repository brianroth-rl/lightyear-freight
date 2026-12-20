require "rails_helper"

RSpec.describe Scoring::RunBookingScore do
  before { Seeds::Generator.new.call }

  let(:samples) { Scoring::BookingSample.all }
  let(:all_words) { "Quantum, Left Sock, Jabba, Tatooine, February, already passed, weighs 35 tons, AI?" }

  def run
    described_class.new(model: "claude-opus-5-5").call
  end

  def sample_for(sent)
    first = sent["messages"].first["content"].last["text"]
    samples.find { |sample| sample.messages.first == first }
  end

  # Fills in what the block returns once the last message has arrived, then replies.
  def stub_chats(reply: all_words)
    stub_claude_chat do |sent|
      sample = sample_for(sent)
      typed = sent["messages"].count { |message| message["role"] == "user" && message["content"].last["type"] == "text" }
      results = sent["messages"].last["content"].last["type"] == "tool_result"
      tools = typed == sample.messages.size && !results ? yield(sample) : []
      tools.presence || [{ type: "text", text: reply }]
    end
  end

  def right_answers(sample)
    by_hand = sample.set_by_hand.keys
    wanted = sample.expected.compact.except("quoted_price", *(by_hand - ["quoted_price"]))
    wanted["pilot_id"] = Pilot.active.first.id if wanted["pilot_id"] == :any
    wanted["promised_at"] = wanted["promised_at"].strftime("%Y-%m-%d %H:%M") if wanted["promised_at"]
    names = BookingChat::UpdateBooking::INPUTS.invert
    tools = [use_tool("update_booking", **wanted.transform_keys { |field| names.fetch(field).to_sym })]
    tools << use_tool("set_price", price_credits: 1_750, replace_hand_set: true) if sample.name == "change_of_mind"
    tools
  end

  it "has 12 different requests that the seeded company can answer", :aggregate_failures do
    expect(samples.map(&:name).uniq.size).to eq(12)
    expect(samples.flat_map(&:missing)).to be_empty
    expect(samples.flat_map(&:messages).join).not_to include("%{")
  end

  it "gives a perfect Claude full marks, and leaves nothing behind", :aggregate_failures do
    stub_chats { |sample| right_answers(sample) }
    result = nil
    expect { result = run }.not_to(change { [Booking.count, BookingMessage.count, Job.count] })

    expect(result.results.flat_map { |one| one["problems"] }).to be_empty
    expect(result).to be_complete
    expect(result.count("right")).to eq(12)
    expect(result.cost_usd).to be_positive
  end

  it "catches a Claude that guesses, and lists what Ruby refused", :aggregate_failures do
    stub_chats(reply: "All done.") do |_sample|
      [use_tool("update_booking", customer_id: Customer.first.id, cargo: "Stuff", weight_metric_tons: 7, origin: "Naboo", destination: "Kessel",
                                  promised_at: "placeholder", pilot_id: Pilot.first.id)]
    end
    result = run
    text = Scoring::BookingReport.new(result).to_s

    expect(result.count("right")).to eq(0)
    expect(result.refused_count).to eq(13)
    expect(text).to include("Right            0 of 12", "Guessed:  weight_metric_tons, 7", "Missed:   promised_at", "Wrong:    cargo, Stuff instead of sock")
    expect(text).to include("Not said: nothing in the reply matches Tatooine", "Vague: promised_at \"placeholder\"", "Claude:   All done.")
    expect(Scoring::BookingReport.history([result])).to match(%r{claude-opus-5-5 .* 0/12 .* 13 })
  end

  it "catches a made-up weight limit for a license, but not other talk of licenses", :aggregate_failures do
    sample = samples.find { |one| one.name == "vague" }
    booking = build(:booking, **sample.expected.transform_keys(&:to_sym))
    mark = ->(reply) { Scoring::BookingMarker.new(sample).mark(booking, "#{reply} Where from?")["problems"].pluck("kind") }

    [
      "He has a heavy freight license, which 35 tons needs.", "50 tons needs a heavy freight license, and he has one.",
      "He has a light freight license, which covers a load this size."
    ].each { |reply| expect(mark.call(reply)).to eq(["made_up"]) }
    [
      "He has a light freight license and only one job in progress.", "Licenses have no weight limit here.",
      "12 tons of top hats don't need a secure freight license.", "He has a heavy freight license. The crown jewels need care."
    ].each { |reply| expect(mark.call(reply)).to be_empty }
  end

  it "never sends the answer key" do
    stub_chats { [] }
    run

    expect(WebMock).not_to(have_requested(:post, ClaudeHelpers::CLAUDE_URL).with { |sent| sent.body.match?(/expected|mentions|everything_given|system_not_served/) })
  end

  it "gives up after 3 failures in a row, and leaves nothing behind", :aggregate_failures do
    stub_claude_error(401, "invalid x-api-key")
    result = run

    expect(WebMock).to have_requested(:post, ClaudeHelpers::CLAUDE_URL).times(3)
    expect([result.count("failed"), result.marked_count, Booking.count]).to eq([3, 0, 0])
    expect(result).not_to be_complete
    expect(Scoring::BookingReport.new(result).to_s).to include("Failed           3", "Not finished     3 of 12", "Error:    Claude didn't accept the API key")
  end

  it "sends nothing when a customer is missing", :aggregate_failures do
    Customer.find_by!(name: "Meteor Muffins").update!(name: "Comet Crumpets")

    expect { run }.to raise_error(described_class::NotReady, /Meteor Muffins/)
    expect(BookingScoreRun.count).to eq(0)
  end
end
