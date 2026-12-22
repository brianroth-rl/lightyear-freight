namespace :destinations do
  desc "Add any destinations and lanes that are missing. Changes nothing else."
  task load: :environment do
    require Rails.root.join("db/seeds/generator")

    missing = Seeds::Generator.destinations.reject { |entry| Destination.exists?(name: entry["name"]) }
    lanes = Destination.transaction do
      missing.each { |entry| Destination.create!(entry) }
      Seeds::Generator.add_lanes
    end
    puts "Added #{missing.size} destinations and #{lanes} lanes."
  end

  desc "Fill in destinations that have no pictures or facts yet. Changes nothing else."
  task profiles: :environment do
    require Rails.root.join("db/seeds/generator")

    facts = Seeds::Generator.destinations.index_by { |entry| entry["name"] }
    missing = Destination.where(picture_url: nil, name: facts.keys).to_a
    Destination.transaction do
      missing.each { |place| place.update!(facts.fetch(place.name).select { |key, _value| place[key].nil? }) }
    end
    puts "Filled in #{missing.size} destinations."
  end
end
