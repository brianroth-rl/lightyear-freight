# Only the Pricing feature used these, and it has been removed.
class DropNoteLabels < ActiveRecord::Migration[7.1]
  def change
    drop_table :job_labels do |t|
      t.references :job, null: false, foreign_key: true, index: { unique: true }
      t.string :model, null: false
      t.string :prompt_version, null: false
      t.string :notes_digest, null: false
      t.json :events, null: false
      t.json :response, null: false
      t.integer :input_tokens, null: false
      t.integer :output_tokens, null: false
      t.decimal :cost_usd, precision: 10, scale: 6
      t.timestamps
    end

    drop_table :label_score_runs do |t|
      t.string :model, null: false
      t.string :prompt_version, null: false
      t.text :instructions, null: false
      t.integer :planned_count, null: false
      t.json :results, null: false
      t.timestamps
    end

    drop_table :label_runs do |t|
      t.integer :status, null: false, default: 0
      t.string :model, null: false
      t.integer :planned_count, null: false
      t.integer :labelled_count, null: false, default: 0
      t.integer :failed_count, null: false, default: 0
      t.decimal :cost_usd, precision: 10, scale: 6, null: false, default: 0
      t.string :error
      t.timestamps
    end
  end
end
