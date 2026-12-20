class Customer < ApplicationRecord
  has_many :jobs, dependent: :restrict_with_error
  has_many :invoices, through: :jobs

  validates :name, presence: true, uniqueness: true
  validates :home_system, :contact_name, :contact_email, presence: true
  validates :payment_terms_days, numericality: { only_integer: true, greater_than: 0 }

  # What other tables may be filtered and sorted by.
  def self.ransackable_attributes(_auth_object = nil)
    %w[name]
  end
end
