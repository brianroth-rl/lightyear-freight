class InvoiceLine < ApplicationRecord
  belongs_to :invoice

  enum :charge_type, {
    freight: 0, docking_wait: 1, redelivery: 2, special_handling: 3, storage: 4, bribe: 5, docking_fee: 6, other_fee: 7, tariff: 8
  }, validate: true

  validates :description, presence: true, length: { maximum: 255 }
  # Freight and tariffs come from the job, so nobody adds them by hand.
  validates :charge_type, inclusion: { in: FeeSchedule::CHARGE_TYPES, message: "can't be added by hand" }, on: :by_hand
  validates :amount, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 1_000_000 }
end
