namespace :accounts do
  desc "Add the sellers and items that are missing, and set each item's unit weight. Changes nothing else."
  task load: :environment do
    require Rails.root.join("db/seeds/generator")

    sellers, items = Account.transaction { Seeds::Generator.add_sellers }
    puts "Added #{sellers} sellers and #{items} items."
  end
end
