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
end
