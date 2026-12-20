require_relative "seeds/generator"
require_relative "seeds/history"

if Customer.exists?
  puts "There is already data here, so nothing was changed. To start again: rake db:reset"
else
  Seeds::Generator.new.call
  Seeds::History.new.call
  puts "Created #{Customer.count} customers, #{Pilot.count} pilots, #{Job.count} jobs, " \
       "#{Note.count} notes and #{Invoice.count} invoices."
end
