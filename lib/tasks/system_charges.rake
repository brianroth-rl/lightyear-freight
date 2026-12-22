namespace :system_charges do
  desc "Add the suggested charges to systems that have none of that kind yet, starting today. Changes nothing else."
  task load: :environment do
    require Rails.root.join("db/seeds/system_charges")

    puts "Added #{Seeds::SystemCharges.add} system charges, starting #{Date.current.to_fs(:long)}."
  end
end
