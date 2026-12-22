class JobChargesController < ApplicationController
  def create
    @job = Job.find_by!(reference: params[:job_id])
    @charge = JobCharge.new(params.require(:job_charge).permit(:charge_type, :description, :amount).merge(job_id: @job.id))

    case @charge.record
    when :added then redirect_to job_path(@job, tab: "invoice", anchor: "details"), notice: "Charge added, with a note on the job."
    when :finished then redirect_to job_path(@job), alert: "This job is no longer in progress, so charges can't be added to it."
    else
      @note = @job.notes.new
      @tab = "invoice"
      render "jobs/show", status: :unprocessable_content
    end
  end
end
