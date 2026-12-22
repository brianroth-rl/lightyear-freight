# Where each destination is on the star map. db/seeds/destinations.yml says how it is measured.
class AddMapPositionToDestinations < ActiveRecord::Migration[7.1]
  def change
    change_table :destinations, bulk: true do |t|
      t.integer :map_x
      t.integer :map_y
    end
  end
end
