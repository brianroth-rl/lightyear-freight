namespace :company do
  desc "Delete every customer, job, invoice, booking and review, and build a fresh history. Needs CONFIRM=replace. Back up first."
  task replace: :environment do
    require Rails.root.join("db/seeds/replacement")

    database = ActiveRecord::Base.connection.current_database
    warning = "This deletes #{Job.count} jobs and everything about them from #{database}. Back it up, then run it again with CONFIRM=replace."
    abort warning unless ENV["CONFIRM"] == "replace"

    Seeds::Replacement.new.call
    puts "#{database} now has #{Account.count} accounts, #{Job.count} jobs, #{Note.count} notes and #{Invoice.count} invoices."
  end
end
