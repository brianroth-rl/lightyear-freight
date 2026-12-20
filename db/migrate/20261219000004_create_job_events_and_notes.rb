class CreateJobEventsAndNotes < ActiveRecord::Migration[7.1]
  def change
    create_table :job_events do |t|
      t.references :job, null: false, foreign_key: true
      t.integer :kind, null: false
      t.string :description, null: false
      t.datetime :occurred_at, null: false
      t.timestamps
    end

    create_table :notes do |t|
      t.references :job, null: false, foreign_key: true
      t.integer :source, null: false
      t.string :author_name, null: false
      t.text :body, null: false
      t.datetime :recorded_at, null: false
      t.timestamps
    end
  end
end
