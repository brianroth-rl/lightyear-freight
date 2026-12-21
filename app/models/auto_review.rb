# The review a job gets by itself after it's delivered: when it is due, and what came of it.
class AutoReview < ApplicationRecord
  # Leaves time for notes that arrive late.
  WAIT = 1.hour
  # The worker normally starts one within seconds of its time.
  LATE_AFTER = 10.minutes

  belongs_to :job
  belongs_to :review, optional: true

  enum :status, { waiting: 0, started: 1, already_reviewed: 2, no_notes: 3, switched_off: 4, over_limit: 5 }

  scope :latest_first, -> { order(id: :desc) }

  # Call this when a job has just been delivered. Does nothing if automatic reviews are off.
  def self.schedule(job)
    return unless AutoReviewSetting.current.enabled?

    auto_review = create!(job:, due_at: WAIT.from_now)
    AutoReviewJob.set(wait_until: auto_review.due_at).perform_later(auto_review.id)
    auto_review
  end

  # Decides whether to go ahead. Returns the new review, or nil if there won't be one. The lock means
  # several jobs at once can't each use the last of the day's limit.
  def start
    setting = AutoReviewSetting.current
    setting.with_lock do
      reload
      next unless waiting?

      reason = reason_to_skip(setting)
      next skip(reason) if reason

      new_review, created = Review.start(job)
      next skip(:already_reviewed) unless created

      update!(status: :started, review: new_review)
      new_review
    end
  end

  def late?
    waiting? && due_at < LATE_AFTER.ago
  end

  private

  def skip(reason)
    update!(status: reason)
    nil
  end

  def reason_to_skip(setting)
    if !setting.enabled? then :switched_off
    elsif reviewed_since_delivery? then :already_reviewed
    elsif job.notes.written.none? then :no_notes
    elsif !setting.room_for_another? then :over_limit
    end
  end

  # A failed review didn't answer anything, so it doesn't count.
  def reviewed_since_delivery?
    job.reviews.where(created_at: created_at..).any? { |review| review.succeeded? || review.pending? }
  end
end
