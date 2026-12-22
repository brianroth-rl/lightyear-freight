require "rails_helper"
require Rails.root.join("db/seeds/generator")

RSpec.describe StarMap do
  subject(:map) { described_class.new }

  def place(name, map_x, map_y) = create(:destination, name:, map_x:, map_y:)

  # 148 pixels is 10,000 light-years.
  describe "a small map" do
    before do
      a = place("A", 0, 0)
      b = place("B", 148, 0)
      c = place("C", 148, 148)
      d = place("D", 0, 1_480)
      place("Island", 5, 5)
      [[a, b], [c, b], [c, d], [d, a]].each { |from, to| Lane.create!(from:, to:) }
    end

    it "follows the lanes, by the shortest way, in both directions", :aggregate_failures do
      expect(map.route("A", "B")).to have_attributes(stops: %w[A B], distance: 10_000, between: [])
      expect(map.route("A", "C")).to have_attributes(stops: %w[A B C], distance: 20_000, between: %w[B])
      expect(map.route("C", "A")).to have_attributes(stops: %w[C B A], distance: 20_000)
      expect(map.route("A", "D").stops).to eq(%w[A D])
      expect(map.nearest("A").map { |route| route.stops.last }).to eq(%w[B C D])
      expect(map.nearest("A", 1).size).to eq(1)
    end

    it "has no route where there is no way there", :aggregate_failures do
      expect(map.route("A", "Island")).to be_nil
      expect(map.route("A", "Nowhere")).to be_nil
      expect(map.route("Nowhere", "Nowhere")).to be_nil
      expect(map.nearest("Island")).to be_empty
    end

    it "keeps each lane once, whichever way round it is given", :aggregate_failures do
      a, b = Destination.where(name: %w[A B]).order(:name).to_a
      expect(Lane.new(from: b, to: a)).not_to be_valid
      expect(Lane.new(from: a, to: a)).not_to be_valid
    end
  end

  describe "the real map" do
    before do
      Seeds::Generator.destinations.each { |entry| Destination.create!(entry) }
      Seeds::Generator.add_lanes
    end

    it "reaches every destination from every other", :aggregate_failures do
      names = Destination.pluck(:name)
      expect(names.size).to eq(28)
      names.each { |name| expect(map.nearest(name, 100).size).to eq(27), name }
    end

    it "gives the travel times in the spec", :aggregate_failures do
      { %w[Corellia Coruscant] => "2.5 days", %w[Corellia Naboo] => "3.1 days", %w[Tatooine Kashyyyk] => "3.6 days", %w[Coruscant Lothal] => "4.6 days",
        %w[Coruscant Exegol] => "4.8 days", %w[Exegol Scarif] => "6.3 days", %w[Exegol Endor] => "7.5 days" }.each do |ends, days|
        expect(described_class.days(map.route(*ends).travel_hours)).to eq(days), ends.join(" to ")
      end
    end

    it "gives the distances in the spec", :aggregate_failures do
      expect(map.route("Exegol", "Scarif").stops)
        .to eq(["Exegol", "Ilum", "Jedha", "Jakku", "Corellia", "Naboo", "Christophsis", "Tatooine", "Scarif"])
      { %w[Exegol Scarif] => 107_800, %w[Corellia Coruscant] => 11_800, %w[Tatooine Kashyyyk] => 41_000,
        %w[Coruscant Exegol] => 69_100, %w[Exegol Endor] => 136_900 }.each do |ends, distance|
        expect(map.route(*ends).distance.round(-2)).to eq(distance), ends.join(" to ")
      end
    end
  end
end
