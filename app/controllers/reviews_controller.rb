class ReviewsController < ApplicationController
  def show
    @review = Review.includes(:job, :issues).find(params[:id])
  end

  def create
    job = Job.find_by!(reference: params[:job_id])
    return redirect_to job_path(job), alert: "There are no notes for Claude to read yet." if job.notes.written.none?

    review, created = find_or_create_review(job)
    ReviewJob.perform_later(review.id) if created
    redirect_to review_path(review)
  end

  private

  # The lock stops a double click from paying for two reviews.
  def find_or_create_review(job)
    job.with_lock do
      pending = job.reviews.latest_first.find(&:pending?)
      [pending || job.reviews.create!(model: Rails.configuration.x.claude.model), pending.nil?]
    end
  end
end
