# A company we deal with can buy, sell or both, so customers become accounts. Everything they have is kept.
# Jobs and bookings still have a customer_id, because that is the part the account plays there.
class TurnCustomersIntoAccounts < ActiveRecord::Migration[7.1]
  def change
    rename_table :customers, :accounts
    rename_column :accounts, :customer_since, :account_since
    change_table :accounts, bulk: true do |t|
      t.string :logo_url, limit: 500
      t.string :wiki_url
    end

    create_table :items do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.string :name, null: false
      t.timestamps
      t.index %i[account_id name], unique: true
    end
  end
end
