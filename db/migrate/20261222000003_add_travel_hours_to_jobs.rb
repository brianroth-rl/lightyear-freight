# How long the trip should take, fixed when a job is booked. Jobs booked before this don't have one.
class AddTravelHoursToJobs < ActiveRecord::Migration[7.1]
  def change
    add_column :jobs, :travel_hours, :integer
  end
end
