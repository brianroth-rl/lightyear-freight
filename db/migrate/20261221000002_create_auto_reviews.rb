class CreateAutoReviews < ActiveRecord::Migration[7.1]
  def change
    create_table :auto_review_settings do |t|
      t.boolean :enabled, null: false, default: false
      t.decimal :daily_limit_usd, precision: 6, scale: 2, null: false, default: 0.25
      t.timestamps
    end

    create_table :auto_reviews do |t|
      t.references :job, null: false, foreign_key: true, index: { unique: true }
      t.references :review, foreign_key: true
      t.integer :status, null: false, default: 0
      t.datetime :due_at, null: false
      t.timestamps
    end
  end
end
