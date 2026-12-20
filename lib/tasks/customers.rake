namespace :customers do
  desc "Fill in customer details that are missing. Changes nothing else."
  task profiles: :environment do
    require Rails.root.join("db/seeds/generator")

    profiles = Seeds::Generator.customer_profiles
    missing = Customer.where(industry: nil, name: profiles.keys).to_a
    Customer.transaction { missing.each { |customer| customer.update!(profiles.fetch(customer.name)) } }
    puts "Filled in #{missing.size} customers."
  end
end
