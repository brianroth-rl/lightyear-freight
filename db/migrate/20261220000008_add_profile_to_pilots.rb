class AddProfileToPilots < ActiveRecord::Migration[7.1]
  def change
    change_table :pilots, bulk: true do |t|
      t.string :call_sign
      t.string :species
      t.string :homeworld
      t.text :about
      t.string :licence
      t.integer :flight_hours
      t.string :phone
      t.date :joined_on
    end
  end
end
