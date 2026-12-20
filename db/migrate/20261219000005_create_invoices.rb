class CreateInvoices < ActiveRecord::Migration[7.1]
  def change
    create_table :invoices do |t|
      t.references :job, null: false, foreign_key: true, index: { unique: true }
      t.string :number, null: false, index: { unique: true }
      t.date :issued_on, null: false
      t.date :due_on, null: false
      t.date :paid_on
      t.timestamps
    end

    create_table :invoice_lines do |t|
      t.references :invoice, null: false, foreign_key: true
      t.integer :charge_type, null: false
      t.string :description, null: false
      t.integer :amount, null: false
      t.timestamps
    end
  end
end
