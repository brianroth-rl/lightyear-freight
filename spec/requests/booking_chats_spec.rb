require "rails_helper"
require "turbo/broadcastable/test_helper"

RSpec.describe "Booking chats" do
  include ActiveJob::TestHelper
  include Turbo::Broadcastable::TestHelper

  let(:booking) { Booking.create! }
  let(:seller) { create(:account, items: [Item.new(name: "Socks"), Item.new(name: "Boots")]) }

  before { create(:job, origin: "Naboo", destination: "Kessel", mass_tonnes: 40, quoted_price: 1_400, promised_at: 1.month.ago) }

  def send_message(text = "Socks to Kessel, please", **)
    post(booking_chat_path(booking), params: { message: text }, **)
  end

  def reply
    perform_enqueued_jobs(only: BookingChatJob)
    booking.reload
  end

  def page
    get booking_path(booking)
    Nokogiri::HTML(response.body)
  end

  def sent_to_claude
    requests = WebMock::RequestRegistry.instance.requested_signatures.hash.keys
    requests.map { |request| JSON.parse(request.body) }
  end

  it "shows the message at once and queues the reply", :aggregate_failures do
    expect { send_message("Socks & <b>boots</b>", as: :turbo_stream) }.to have_enqueued_job(BookingChatJob).once
    expect(response.body).to include("Socks &amp; &lt;b&gt;boots", "Claude is thinking")
    expect(booking.reload).to be_chat_waiting
    get jobs_path
    expect(response.body).to include("Unfinished bookings")
  end

  it "runs Claude's lookups, fills in the booking and shows the reply live", :aggregate_failures do
    stub_claude_stream(
      [{ type: "text", text: "One moment." }, use_tool("pilots"), use_tool("update_booking", seller_id: seller.id, item: "Socks", destination: "Kessel", weight_metric_tons: 40)],
      [{ type: "text", text: "Where from? <i>Naboo</i> again?" }]
    )
    send_message
    live = capture_turbo_stream_broadcasts(booking) { reply }

    expect(booking).to have_attributes(chat_status: "idle", cargo: "Socks", destination: "Kessel", mass_tonnes: 40, quoted_price: 1_400)
    expect(live.pluck("target")).to include("chat_messages", "chat_live", "chat_cost", "field_cargo", "field_destination", "field_quoted_price")
    expect(live.pluck("target")).not_to include("field_customer_id")

    expect(booking.messages.in_order.map(&:role)).to eq(%w[user assistant user assistant])
    chat = page.at_css("#chat_messages").text.squish
    expect(chat).to include("Socks to Kessel, please", "One moment.", "Checked which pilots are available", "Updated the booking", "<i>Naboo</i> again?")
    # 2 calls, each 100 tokens in, 1,000 written to the cache, 2,000 read from it and 50 out.
    expect(page.at_css("#chat_cost").text).to eq("$0.0136")
    expect(page.at_css("#chat_calls").text).to include("3,100 tokens in (2,000 from cache), 50 out, $0.0068")
  end

  it "sends the conversation back exactly as it was, only ever adding to it", :aggregate_failures do
    stub_claude_stream([use_tool("pilots")], [{ type: "text", text: "Where from?" }], [{ type: "text", text: "Noted." }])
    send_message
    reply
    booking.change_by_hand(seller_id: seller.id, cargo: "Boots")
    booking.save!
    allow(BookingChat::Prompt).to receive(:setup).and_return("model" => "other", "system" => "Changed", "tools" => [])
    send_message("From Naboo")
    reply

    first, second, third = sent_to_claude
    expect([second, third].map { |sent| sent.slice("model", "system", "tools") }).to all(eq(first.slice("model", "system", "tools")))
    expect(second["messages"].first(1)).to eq(first["messages"])
    expect(third["messages"].first(3)).to eq(second["messages"])
    expect(third["messages"].last["content"].pluck("text").join).to include('"item": "Boots"', '"set_by_hand"', "From Naboo")
    expect(first["tools"].pluck("name")).to eq(%w[find_customers find_sellers past_jobs pilots suggest_price update_booking set_price])
    expect(first).to include("stream" => true, "cache_control" => { "type" => "ephemeral" })
  end

  it "won't send a blank, long, early or extra message", :aggregate_failures do
    {
      -> { send_message("  ", as: :turbo_stream) } => "Type a message first", -> { send_message("a" * 10_001, as: :turbo_stream) } => "too long",
      -> { 2.times { send_message(as: :turbo_stream) } } => "still replying"
    }.each do |action, reason|
      action.call
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(reason)
    end
    expect(booking.messages.count).to eq(1)

    stub_const("HasChat::MAX_MESSAGES", 1)
    booking.reload.chat_idle!
    send_message
    expect(flash[:alert]).to include("reached")
    booking.discarded!
    send_message
    expect(flash[:alert]).to include("already finished")
  end

  it "explains a failure, and tries again from where it stopped", :aggregate_failures do
    stub_claude_error(500, "Overloaded")
    send_message
    live = capture_turbo_stream_broadcasts(booking) { reply }
    expect(live.last.to_html).to include("Claude returned an error (500): Overloaded", "Try again")
    expect(page.at_css("#chat_live").text).to include("Overloaded")

    stub_claude_stream([{ type: "text", text: "Back again." }])
    patch booking_chat_path(booking)
    reply
    expect(booking.messages.in_order.map(&:role)).to eq(%w[user assistant])
    expect { patch booking_chat_path(booking) }.not_to have_enqueued_job
  end

  it "keeps the cost of an answer that was cut off, but leaves it out of the conversation", :aggregate_failures do
    stub_claude_stream([{ type: "text", text: "Well" }], stop_reason: "max_tokens")
    send_message
    reply
    expect(booking).to have_attributes(chat_status: "failed", chat_error: a_string_including("cut off"))
    expect(booking.chat_cost).to be_positive
    expect(BookingChat::Prompt.new(booking).request[:messages].size).to eq(1)
    expect(page.at_css("#chat_messages").text).not_to include("Well")
  end

  it "stops after 8 calls without an answer", :aggregate_failures do
    stub_claude_stream([use_tool("pilots")])
    send_message
    reply
    expect(booking.chat_error).to include("8 times")
    expect(a_request(:post, ClaudeHelpers::CLAUDE_URL)).to have_been_made.times(8)
  end

  it "doesn't reply once the booking is finished, or twice if a newer try took over", :aggregate_failures do
    send_message
    booking.reload.update!(chat_active_at: 5.minutes.ago)
    expect(page.at_css("#chat_live").text).to include("Is the Sidekiq worker running?")
    patch booking_chat_path(booking)
    stub_claude_stream([{ type: "text", text: "Hello." }])
    reply
    expect(a_request(:post, ClaudeHelpers::CLAUDE_URL)).to have_been_made.once

    send_message
    booking.reload.discarded!
    reply
    expect(a_request(:post, ClaudeHelpers::CLAUDE_URL)).to have_been_made.once
  end

  it "lets the page catch up on anything it missed", :aggregate_failures do
    send_message
    get booking_chat_path(booking), as: :turbo_stream
    expect(response).to have_http_status(:no_content)

    stub_claude_stream([{ type: "text", text: "Hello there." }])
    reply
    get booking_chat_path(booking), as: :turbo_stream
    expect(response.body).to include("Hello there.", "field_quoted_price")
  end
end
