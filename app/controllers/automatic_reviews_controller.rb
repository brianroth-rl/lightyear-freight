# The switch and spending limit for automatic reviews, and what the latest ones did.
class AutomaticReviewsController < ApplicationController
  before_action :set_page

  def show; end

  def update
    if @setting.update(params.require(:auto_review_setting).permit(:enabled, :daily_limit_usd))
      redirect_to automatic_reviews_path, notice: "Saved. Automatic reviews are #{@setting.enabled? ? 'on' : 'off'}."
    else
      render :show, status: :unprocessable_content
    end
  end

  private

  def set_page
    @setting = AutoReviewSetting.current
    @auto_reviews = AutoReview.latest_first.includes(:review, job: :customer).page(params[:page])
    @average_cost = Review.average(:cost_usd)
  end
end
