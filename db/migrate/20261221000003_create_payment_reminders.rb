class CreatePaymentReminders < ActiveRecord::Migration[7.1]
  def change
    create_table :payment_reminders do |t|
      t.references :invoice, null: false, foreign_key: true, index: false
      t.integer :stage, null: false
      t.integer :status, null: false, default: 0
      t.string :subject, null: false
      t.text :body, null: false
      t.integer :amount, null: false
      t.boolean :edited, null: false, default: false
      t.date :prepared_on, null: false
      t.datetime :decided_at
      t.timestamps
      t.index %i[invoice_id stage], unique: true
      t.index :status
    end
  end
end
