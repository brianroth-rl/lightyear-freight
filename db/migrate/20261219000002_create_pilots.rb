class CreatePilots < ActiveRecord::Migration[7.1]
  def change
    create_table :pilots do |t|
      t.string :name, null: false, index: { unique: true }
      t.string :ship_name, null: false, index: { unique: true }
      t.integer :status, null: false, default: 0
      t.timestamps
    end
  end
end
