class CreateJobs < ActiveRecord::Migration[7.1]
  def change
    create_table :jobs do |t|
      t.string :reference, null: false, index: { unique: true }
      t.references :customer, null: false, foreign_key: true
      t.references :pilot, null: false, foreign_key: true
      t.string :origin, null: false
      t.string :destination, null: false
      t.string :cargo, null: false
      t.integer :mass_tonnes, null: false
      t.integer :quoted_price, null: false
      t.integer :status, null: false, default: 0, index: true
      t.datetime :promised_at, null: false
      t.datetime :picked_up_at
      t.datetime :delivered_at
      t.timestamps
    end
  end
end
