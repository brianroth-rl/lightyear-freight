# Changes who will fly a job that hasn't been picked up yet.
class JobPilotsController < ApplicationController
  before_action :set_job

  def edit; end

  def update
    case @job.change_pilot(Pilot.find_by(id: params[:pilot_id]))
    when :changed
      # A warning that the job is at risk says if its pilot is busy.
      RuleChecksJob.perform_later("change")
      redirect_to job_path(@job), notice: "#{@job.pilot.name} will fly this job now."
    when :started then refuse_started
    else
      @problem = "Choose a different pilot who is active."
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def set_job
    @job = Job.find_by!(reference: params[:job_id])
    refuse_started unless @job.scheduled?
  end

  def refuse_started
    redirect_to job_path(@job), alert: "The pilot can only be changed while a job is scheduled."
  end
end
