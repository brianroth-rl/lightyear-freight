class AddPlannedPickupToJobs < ActiveRecord::Migration[7.1]
  def change
    change_table :jobs, bulk: true do |t|
      t.datetime :planned_pickup_at
      # When the pilot was given the job, which is the earliest they could set off for it.
      t.datetime :pilot_assigned_at
    end
  end
end
