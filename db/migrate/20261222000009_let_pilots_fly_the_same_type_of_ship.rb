class LetPilotsFlyTheSameTypeOfShip < ActiveRecord::Migration[7.1]
  def change
    remove_index :pilots, :ship_name, unique: true
  end
end
