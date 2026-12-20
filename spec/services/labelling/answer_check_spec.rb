require "rails_helper"

RSpec.describe Labelling::AnswerCheck do
  let(:note) { create(:note, body: "Two hours while they counted the “spoons”.") }

  def event(**changes)
    { quote: note.body, note_id: note.id, what: "waiting", cause: "customer", quantity: 2.0, **changes }
  end

  # Goes through a reply from the API, because the gem reads that differently from an object built here.
  def check(*events)
    stub_claude(text: { events: }.to_json)
    prompt = Labelling::Prompt.new(note.job.reload)
    answer = ClaudeCall.new(prompt, model: "claude-haiku-5-5", answer: Labelling::Answer).call.answer
    described_class.new(answer, note.job).call
  end

  it "accepts an event whose quote is in the note, forgiving the quotation marks" do
    expect(check(event(quote: 'counted the "spoons"')).sole).to eq(
      "what" => "waiting", "cause" => "customer", "quantity" => 2.0, "note_id" => note.id,
      "quote" => 'counted the "spoons"', "problem" => nil
    )
  end

  it "rejects what it can't trust", :aggregate_failures do
    expect(check(event(quote: "Nine hours")).sole["problem"]).to eq("The quote isn't in the note.")
    expect(check(event(note_id: 0)).sole["problem"]).to eq("That note isn't on this job.")
    expect(check(event(quantity: 0.0)).sole["problem"]).to eq("The quantity has to be more than zero.")
    expect(check(event(cause: "gremlins")).sole["problem"]).to eq("That type or cause doesn't exist.")
    expect(check(event, event(cause: "us")).pluck("problem")).to eq([nil, "Claude reported this twice."])
  end

  it "allows a missing quantity, and ignores one where it means nothing", :aggregate_failures do
    expect(check(event(quantity: nil)).sole).to include("quantity" => nil, "problem" => nil)
    expect(check(event(what: "redelivery", quantity: 1.0)).sole).to include("quantity" => nil, "problem" => nil)
  end
end
