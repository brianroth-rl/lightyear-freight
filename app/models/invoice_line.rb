class InvoiceLine < ApplicationRecord
  belongs_to :invoice

  enum :charge_type, { freight: 0, docking_wait: 1, redelivery: 2, special_handling: 3, storage: 4 }

  validates :charge_type, :description, presence: true
  validates :amount, numericality: { only_integer: true, greater_than: 0 }
end
