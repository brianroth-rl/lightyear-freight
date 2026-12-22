# What a job pays for docking and for passing through systems, fixed when it is booked like the tariff.
class AddSystemFeesToJobs < ActiveRecord::Migration[7.1]
  def change
    change_table :jobs, bulk: true do |t|
      t.integer :docking_fee
      t.json :transit_fees
    end
  end
end
