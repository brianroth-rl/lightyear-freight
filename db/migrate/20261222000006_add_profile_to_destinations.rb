# Pictures and facts for the summary panel. db/seeds/destinations.yml says where they come from.
class AddProfileToDestinations < ActiveRecord::Migration[7.1]
  def change
    change_table :destinations, bulk: true do |t|
      t.string :picture_url, limit: 500
      t.string :scenery_url, limit: 500
      t.string :wiki_url
      t.string :sector
      t.string :grid_square
      t.string :climate
      t.string :population
      t.string :natives
      t.integer :day_hours
      t.integer :diameter_km
      t.integer :suns
      t.integer :moons
    end
  end
end
