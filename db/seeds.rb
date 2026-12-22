require_relative "seeds/generator"
require_relative "seeds/system_charges"

if Account.exists?
  puts "There is already data here, so nothing was changed. To start again: rake db:reset"
else
  Seeds::Generator.new.call
  Seeds::SystemCharges.add
  puts "Created #{Account.count} accounts, #{Pilot.count} pilots, #{Job.count} jobs, " \
       "#{Note.count} notes and #{Invoice.count} invoices."
end
