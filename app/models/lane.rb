# Joins two destinations that ships can fly between directly. It works in both directions.
class Lane < ApplicationRecord
  belongs_to :from, class_name: "Destination"
  belongs_to :to, class_name: "Destination"

  # The same two places are always saved in the same order, so a lane can't be added twice.
  before_validation { self.from, self.to = to, from if from && to && from.id > to.id }

  validates :to_id, uniqueness: { scope: :from_id }, comparison: { other_than: :from_id }
end
