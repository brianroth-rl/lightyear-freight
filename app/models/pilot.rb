class Pilot < ApplicationRecord
  has_many :jobs, dependent: :restrict_with_error

  enum :status, { active: 0, on_leave: 1, grounded: 2 }

  validates :name, :ship_name, presence: true, uniqueness: true
end
