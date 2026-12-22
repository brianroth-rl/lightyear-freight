require "rails_helper"

RSpec.describe Drafting::LiveBox do
  it "reads the text from however much of the answer has arrived", :aggregate_failures do
    whole = { note: "Said \"no\".\nTwice \\ slowly." }.to_json
    texts = (0..whole.size).map { |size| described_class.read(whole[0, size], :note) }
    expect(texts.first).to be_nil
    expect(texts.last).to eq("Said \"no\".\nTwice \\ slowly.")
    expect(texts.compact).to all(satisfy { |text| texts.last.start_with?(text) })
    expect(described_class.read('{"note": "caf\u00', :note)).to eq("caf")
  end
end
