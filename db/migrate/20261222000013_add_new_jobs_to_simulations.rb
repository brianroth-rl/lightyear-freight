class AddNewJobsToSimulations < ActiveRecord::Migration[7.1]
  def change
    add_column :simulations, :new_jobs, :integer, null: false, default: 0
  end
end
