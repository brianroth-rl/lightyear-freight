# Something an account sells, and what one of them weighs.
class Item < ApplicationRecord
  belongs_to :account

  normalizes :name, with: ->(name) { name.squish }
  validates :name, presence: true, uniqueness: { scope: :account_id }
  validates :unit_weight_kg, numericality: { greater_than: 0 }, allow_nil: true

  # What this many weigh, in whole metric tons, rounded up. Nil if we don't know what one weighs.
  def tons_for(quantity)
    (unit_weight_kg * quantity / 1_000).ceil if unit_weight_kg
  end
end
