# One click of "Label notes": how far it has got and what it has cost.
class LabelRun < ApplicationRecord
  # It is saved after every job, so one that has been quiet this long isn't coming back.
  STUCK_AFTER = 5.minutes
  LOCK = "lightyear_label_run".freeze

  enum :status, { queued: 0, running: 1, finished: 2, failed: 3 }

  validates :model, presence: true
  validates :planned_count, numericality: { only_integer: true, greater_than: 0 }

  # Returns the new run, or nil if one is already going. The lock stops a double click from paying twice.
  def self.start(**attributes)
    locked = connection.get_advisory_lock(LOCK, 5)
    create!(**attributes) if locked && !last&.pending?
  ensure
    connection.release_advisory_lock(LOCK) if locked
  end

  def pending?
    (queued? || running?) && !stuck?
  end

  def stuck?
    (queued? || running?) && updated_at < STUCK_AFTER.ago
  end
end
