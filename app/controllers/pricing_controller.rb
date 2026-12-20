class PricingController < ApplicationController
  def index
    report = Pricing::Report.new
    @customers = report.flagged_customers
    @destinations = report.destinations
    @label_run = LabelRun.last
    @waiting = JobLabel.jobs_to_label.size
    @estimate = Scoring::LabelEstimate.new(Rails.configuration.x.claude.label_model).describe(@waiting) if @waiting.positive?
  end

  def show
    @customer = Customer.find(params[:customer_id])
    @figures, @before = Pricing::Report.new.customer(@customer)
  end
end
