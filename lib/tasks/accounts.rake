namespace :accounts do
  desc "Add the sellers and items that are missing. Changes nothing else."
  task load: :environment do
    require Rails.root.join("db/seeds/generator")

    sellers, items = Account.transaction { Seeds::Generator.add_sellers }
    puts "Added #{sellers} sellers and #{items} items."
  end

  desc "Fill in customer details that are missing. Changes nothing else."
  task profiles: :environment do
    require Rails.root.join("db/seeds/generator")

    profiles = Seeds::Generator.customer_profiles
    missing = Account.where(industry: nil, name: profiles.keys).to_a
    Account.transaction { missing.each { |account| account.update!(profiles.fetch(account.name)) } }
    puts "Filled in #{missing.size} accounts."
  end
end
