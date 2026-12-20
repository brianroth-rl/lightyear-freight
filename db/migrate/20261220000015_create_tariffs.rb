class CreateTariffs < ActiveRecord::Migration[7.1]
  def change
    create_table :tariffs do |t|
      t.references :destination, null: false, foreign_key: true, index: false
      t.decimal :rate, precision: 5, scale: 2, null: false
      t.date :starts_on, null: false
      t.timestamps
      t.index %i[destination_id starts_on], unique: true
    end
  end
end
