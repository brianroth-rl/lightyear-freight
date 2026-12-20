class CreateCustomers < ActiveRecord::Migration[7.1]
  def change
    create_table :customers do |t|
      t.string :name, null: false, index: { unique: true }
      t.string :home_system, null: false
      t.string :contact_name, null: false
      t.string :contact_email, null: false
      t.integer :payment_terms_days, null: false, default: 30
      t.timestamps
    end
  end
end
