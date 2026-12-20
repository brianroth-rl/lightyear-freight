class CreateIssues < ActiveRecord::Migration[7.1]
  def change
    create_table :issues do |t|
      t.references :job, null: false, foreign_key: true, index: false
      t.integer :kind, null: false
      t.integer :status, null: false, default: 0, index: true
      t.text :evidence, null: false
      t.integer :amount
      t.string :dismissal_reason
      t.datetime :arose_at, null: false
      t.timestamps

      t.index [:job_id, :kind], unique: true
    end
  end
end
