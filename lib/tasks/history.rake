namespace :history do
  desc "Add two years of older jobs to the existing data. Erases nothing."
  task load: :environment do
    require Rails.root.join("db/seeds/history")

    abort "There is no company yet. Run rake db:setup, which includes the history." if Customer.none?
    abort "The history is already here, so nothing was changed." if Seeds::History.loaded?

    puts "Added #{Seeds::History.new.call} jobs. There are now #{Job.count}."
  end
end
