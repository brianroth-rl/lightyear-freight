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
    when :too_late then refuse("That pilot can't deliver this job in time. Choose one who can.")
    when :too_heavy then refuse("That pilot's license doesn't cover #{@job.mass_tonnes} metric tons.")
    else refuse("Choose a different pilot who is active.")
    end
  end

  private

  def set_job
    @job = Job.find_by!(reference: params[:job_id])
    refuse_started unless @job.scheduled?
  end

  def refuse(problem)
    @problem = problem
    render :edit, status: :unprocessable_content
  end

  def refuse_started
    redirect_to job_path(@job), alert: "The pilot can only be changed while a job is scheduled."
  end
end
