require "rails_helper"

RSpec.describe Note do
  it { is_expected.to validate_presence_of(:author_name) }
  it { is_expected.to validate_presence_of(:body) }
  it { is_expected.to validate_length_of(:body).is_at_most(5_000) }

  it "is stamped with the current time unless one is given" do
    freeze_time do
      expect(create(:note).recorded_at).to eq(Time.current)
      expect(create(:note, recorded_at: 1.day.ago).recorded_at).to eq(1.day.ago)
    end
  end
end
