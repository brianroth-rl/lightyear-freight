# Runs an hour after a delivery and starts the review, if it should still happen. Deciding is free and
# safe to repeat, so this can be retried. ReviewJob, which spends the money, never is.
class AutoReviewJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 3
  discard_on ActiveRecord::RecordNotFound

  def perform(auto_review_id)
    auto_review = AutoReview.find(auto_review_id)
    # Left over from before the database was reset, when another record had this number.
    return if auto_review.due_at > 1.minute.from_now

    review = auto_review.start
    ReviewJob.perform_later(review.id) if review
  end
end
