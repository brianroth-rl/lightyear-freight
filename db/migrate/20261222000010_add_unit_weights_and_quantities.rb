class AddUnitWeightsAndQuantities < ActiveRecord::Migration[7.1]
  def change
    add_column :items, :unit_weight_kg, :decimal, precision: 10, scale: 3
    add_column :bookings, :quantity, :integer
    add_column :jobs, :quantity, :integer
  end
end
