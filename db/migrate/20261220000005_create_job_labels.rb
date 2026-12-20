class CreateJobLabels < ActiveRecord::Migration[7.1]
  def change
    create_table :job_labels do |t|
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

    create_table :label_score_runs do |t|
      t.string :model, null: false
      t.string :prompt_version, null: false
      t.text :instructions, null: false
      t.integer :planned_count, null: false
      t.json :results, null: false
      t.timestamps
    end
  end
end
