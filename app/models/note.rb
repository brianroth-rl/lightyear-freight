class Note < ApplicationRecord
  belongs_to :job

  enum :source, { pilot: 0, dispatcher: 1, customer_call: 2 }, validate: true

  before_validation { self.recorded_at ||= Time.current }

  validates :author_name, :body, :recorded_at, presence: true
  validates :body, length: { maximum: 5_000 }

  scope :chronological, -> { order(:recorded_at, :id) }
end
