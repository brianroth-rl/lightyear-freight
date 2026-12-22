class CreateSimulations < ActiveRecord::Migration[7.1]
  def change
    create_table :simulations do |t|
      t.boolean :enabled, null: false, default: false
      t.datetime :switched_on_at
      # Everything up to this moment has happened.
      t.datetime :simulated_through
      # What the last run did.
      t.integer :pickups, null: false, default: 0
      t.integer :deliveries, null: false, default: 0
      t.integer :payments, null: false, default: 0
      t.text :problem
      t.timestamps
    end
    # When somebody marked a paid invoice as unpaid again.
    add_column :invoices, :payment_undone_at, :datetime
  end
end
