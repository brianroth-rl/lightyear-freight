class JobStepsController < ApplicationController
  include NoteDrafting

  before_action :set_job

  def new
    @step = JobStep.new(@job, params[:name])
  end

  def create
    @step = JobStep.new(@job, params[:name], occurred_at: params.dig(:step, :occurred_at).to_s, note: note_params)
    return draft_note(@step.note, step: @step, page: :new) if params[:draft]

    if @step.save
      flash[:invoice_number] = @job.invoice&.number
      redirect_to job_path(@job), notice: notice_for(@step)
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  def notice_for(step)
    ["#{step.description}.", ("Invoice #{@job.invoice.number} created." if step.name == "deliver")].compact.join(" ")
  end

  def set_job
    @job = Job.find_by!(reference: params[:job_id])
    return if JobStep.available_for(@job).include?(params[:name])

    redirect_to job_path(@job), notice: "That step doesn't apply to this job now."
  end
end
