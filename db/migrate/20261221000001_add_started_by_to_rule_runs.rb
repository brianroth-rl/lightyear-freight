class AddStartedByToRuleRuns < ActiveRecord::Migration[7.1]
  def change
    # Every run so far was started with the button, which is 0.
    add_column :rule_runs, :started_by, :integer, null: false, default: 0
  end
end
