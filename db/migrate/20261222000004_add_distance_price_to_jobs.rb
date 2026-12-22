# How much distance added to a job's suggested price, or took off it, when it was booked. Jobs booked before
# distance counted don't have one.
class AddDistancePriceToJobs < ActiveRecord::Migration[7.1]
  def change
    add_column :jobs, :distance_price, :integer
  end
end
