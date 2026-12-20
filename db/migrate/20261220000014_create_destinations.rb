class CreateDestinations < ActiveRecord::Migration[7.1]
  def change
    create_table :destinations do |t|
      t.string :name, null: false, index: { unique: true }
      t.string :region, null: false
      t.string :terrain
      t.string :port
      t.string :known_for
      t.text :about
      t.timestamps
    end
    add_index :jobs, :destination
  end
end
