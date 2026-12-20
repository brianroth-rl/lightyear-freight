require "rails_helper"

RSpec.describe Pilot do
  subject { build(:pilot) }

  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_uniqueness_of(:name).case_insensitive }
  it { is_expected.to validate_uniqueness_of(:ship_name).case_insensitive }
end
