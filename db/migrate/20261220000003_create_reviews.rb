class CreateReviews < ActiveRecord::Migration[7.1]
  def change
    create_table :reviews do |t|
      t.references :job, null: false, foreign_key: true
      t.integer :status, null: false, default: 0
      t.string :model, null: false
      t.string :prompt_version
      t.json :request
      t.json :response
      t.json :findings
      t.integer :input_tokens
      t.integer :output_tokens
      t.decimal :cost_usd, precision: 10, scale: 6
      t.integer :duration_ms
      t.string :error
      t.timestamps
    end

    change_table :issues, bulk: true do |t|
      t.references :review, foreign_key: true
      # Blank for rule-based issues. Not null, because MySQL lets a unique index repeat nulls.
      t.string :charge_type, null: false, default: ""
      t.string :calculation
      t.text :explanation
      t.index [:job_id, :kind, :charge_type], unique: true
      t.remove_index column: [:job_id, :kind], unique: true
    end
  end
end
