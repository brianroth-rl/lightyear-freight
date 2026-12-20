class AddChatToBookings < ActiveRecord::Migration[7.1]
  def change
    change_table :bookings, bulk: true do |t|
      t.json :hand_set
      t.json :chat_setup
      t.integer :chat_status, null: false, default: 0
      t.integer :chat_run, null: false, default: 0
      t.datetime :chat_active_at
      t.string :chat_error
    end

    create_table :booking_messages do |t|
      t.references :booking, null: false, foreign_key: true
      t.integer :role, null: false
      t.text :typed
      t.json :content, null: false
      t.boolean :usable, null: false, default: true
      t.integer :input_tokens
      t.integer :cache_write_tokens
      t.integer :cache_read_tokens
      t.integer :output_tokens
      t.decimal :cost_usd, precision: 10, scale: 6
      t.integer :duration_ms
      t.timestamps
    end
  end
end
