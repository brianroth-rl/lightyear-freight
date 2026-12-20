class ReviewJob < ApplicationJob
  queue_as :default
  # Every attempt can cost money, so a failed review waits for the manager to try again.
  sidekiq_options retry: false

  def perform(review_id)
    review = Review.find(review_id)
    return unless review.queued?

    UnbilledCharges::RunReview.new(review).call
  end
end
