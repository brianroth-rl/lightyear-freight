class CreateRuleRuns < ActiveRecord::Migration[7.1]
  def change
    create_table :rule_runs do |t|
      t.integer :opened_count, null: false
      t.integer :resolved_count, null: false
      t.timestamps
    end
  end
end
