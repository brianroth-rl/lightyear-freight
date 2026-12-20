class CreateBookings < ActiveRecord::Migration[7.1]
  def change
    create_table :bookings do |t|
      t.integer :status, null: false, default: 0
      t.references :customer, foreign_key: true
      t.references :pilot, foreign_key: true
      t.references :job, foreign_key: true, index: { unique: true }
      t.string :cargo
      t.integer :mass_tonnes
      t.string :origin
      t.string :destination
      t.datetime :promised_at
      t.integer :quoted_price
      t.timestamps
    end
  end
end
