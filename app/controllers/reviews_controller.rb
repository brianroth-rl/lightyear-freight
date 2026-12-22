class ReviewsController < ApplicationController
  def show
    @review = Review.includes(:job, :issues).find(params[:id])
  end

  def create
    job = Job.find_by!(reference: params[:job_id])
    return redirect_to job_path(job, tab: "reviews", anchor: "details"), alert: "There are no notes for Claude to read yet." if job.notes.written.none?

    review, created = Review.start(job)
    ReviewJob.perform_later(review.id) if created
    redirect_to review_path(review)
  end
end
