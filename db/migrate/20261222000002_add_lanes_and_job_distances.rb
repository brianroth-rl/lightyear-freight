# The lanes ships travel along, and the distance and route that are fixed on a job when it is booked.
class AddLanesAndJobDistances < ActiveRecord::Migration[7.1]
  def change
    create_table :lanes do |t|
      t.references :from, null: false, foreign_key: { to_table: :destinations }, index: false
      t.references :to, null: false, foreign_key: { to_table: :destinations }
      t.timestamps
      t.index %i[from_id to_id], unique: true
    end

    change_table :jobs, bulk: true do |t|
      t.integer :distance_light_years
      t.json :route_stops
    end
  end
end
