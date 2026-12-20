class AddPicturesToPilots < ActiveRecord::Migration[7.1]
  def change
    change_table :pilots, bulk: true do |t|
      t.string :picture_url
      t.string :wiki_url
    end
  end
end
