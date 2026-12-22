# Something an account sells. For now it is only a name.
class Item < ApplicationRecord
  belongs_to :account

  normalizes :name, with: ->(name) { name.squish }
  validates :name, presence: true, uniqueness: { scope: :account_id }
end
