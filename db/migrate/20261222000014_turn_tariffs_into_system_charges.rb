# Systems charge for docking and transit too. Tariffs were a percentage of the price and are now credits per metric ton, so
# the old rates mean nothing any more. No job was ever booked with one.
class TurnTariffsIntoSystemCharges < ActiveRecord::Migration[7.1]
  def up
    execute "DELETE FROM tariffs"
    rename_table :tariffs, :system_charges
    change_table :system_charges, bulk: true do |t|
      t.rename :rate, :amount
      t.change :amount, :decimal, precision: 8, scale: 2, null: false
      t.integer :kind, null: false, default: 0
      t.index %i[destination_id kind starts_on], unique: true
      t.remove_index %i[destination_id starts_on]
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
