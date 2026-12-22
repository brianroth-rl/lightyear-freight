class JobEvent < ApplicationRecord
  belongs_to :job

  # Arriving and docking were steps of their own until December 2026, so older timelines still have them.
  enum :kind, { picked_up: 0, arrived: 1, docked: 2, delayed: 3, delivered: 4, cancelled: 5 }

  validates :kind, :description, :occurred_at, presence: true

  scope :chronological, -> { order(:occurred_at, :id) }
end
