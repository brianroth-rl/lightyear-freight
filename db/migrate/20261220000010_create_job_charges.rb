class CreateJobCharges < ActiveRecord::Migration[7.1]
  def change
    create_table :job_charges do |t|
      t.references :job, null: false, foreign_key: true
      t.integer :charge_type, null: false
      t.string :description, null: false
      t.integer :amount, null: false
      t.timestamps
    end
  end
end
