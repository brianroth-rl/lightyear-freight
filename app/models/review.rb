# One run of Claude on one job, with everything that was sent and received.
class Review < ApplicationRecord
  # Free Sidekiq loses a job if the worker dies while running it. A review that has been
  # waiting this long isn't coming back.
  STUCK_AFTER = 5.minutes

  belongs_to :job
  has_many :issues, dependent: :nullify
  has_one :auto_review, dependent: :nullify

  enum :status, { queued: 0, running: 1, succeeded: 2, failed: 3 }

  validates :model, presence: true

  # Returns the review, and whether it is new. A review that is still waiting is used again, and the
  # lock stops two clicks at once from paying for two.
  def self.start(job)
    job.with_lock do
      pending = job.reviews.latest_first.find(&:pending?)
      [pending || job.reviews.create!(model: Rails.configuration.x.claude.model), pending.nil?]
    end
  end

  def self.latest_first
    order(id: :desc)
  end

  # Waiting for an answer that may still come.
  def pending?
    (queued? || running?) && !stuck?
  end

  def stuck?
    (queued? || running?) && updated_at < STUCK_AFTER.ago
  end

  def fail_with!(message)
    update!(status: :failed, error: message.truncate(255))
  end
end
