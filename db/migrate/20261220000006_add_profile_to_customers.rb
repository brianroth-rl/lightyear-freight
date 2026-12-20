class AddProfileToCustomers < ActiveRecord::Migration[7.1]
  def change
    change_table :customers, bulk: true do |t|
      t.string :industry
      t.text :about
      t.string :contact_role
      t.string :phone
      t.string :address
      t.integer :employees
      t.date :customer_since
    end
  end
end
