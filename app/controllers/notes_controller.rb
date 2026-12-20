class NotesController < ApplicationController
  def create
    @job = Job.find_by!(reference: params[:job_id])
    @note = @job.notes.new(note_params)

    if @note.save
      redirect_to job_path(@job, anchor: "notes"), notice: "Note added."
    else
      render "jobs/show", status: :unprocessable_entity
    end
  end

  private

  def note_params
    params.require(:note).permit(:source, :author_name, :body)
  end
end
