namespace :destinations do
  desc "Add any destinations that are missing. Changes nothing else."
  task load: :environment do
    require Rails.root.join("db/seeds/generator")

    missing = Seeds::Generator.destinations.reject { |entry| Destination.exists?(name: entry["name"]) }
    Destination.transaction { missing.each { |entry| Destination.create!(entry) } }
    puts "Added #{missing.size} destinations."
  end
end
