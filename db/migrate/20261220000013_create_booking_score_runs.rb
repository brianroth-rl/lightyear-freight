class CreateBookingScoreRuns < ActiveRecord::Migration[7.1]
  def change
    create_table :booking_score_runs do |t|
      t.string :model, null: false
      t.string :prompt_version, null: false
      t.text :instructions, null: false
      t.integer :planned_count, null: false
      t.json :results, null: false
      t.timestamps
    end
  end
end
