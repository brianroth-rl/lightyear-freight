class CreateLabelRuns < ActiveRecord::Migration[7.1]
  def change
    create_table :label_runs do |t|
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
