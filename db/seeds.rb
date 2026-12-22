require_relative "seeds/generator"

if Account.exists?
  puts "There is already data here, so nothing was changed. To start again: rake db:reset"
else
  Seeds::Generator.new.call
  puts "Created #{Account.count} accounts, #{Pilot.count} pilots, #{Job.count} jobs, " \
       "#{Note.count} notes and #{Invoice.count} invoices."
end
