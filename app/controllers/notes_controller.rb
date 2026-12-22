class NotesController < ApplicationController
  include NoteDrafting

  def create
    @job = Job.find_by!(reference: params[:job_id])
    @note = @job.notes.new(note_params)
    return draft_note(@note, page: "jobs/show") if params[:draft]

    if @note.save
      redirect_to job_path(@job, anchor: "details"), notice: "Note added."
    else
      render "jobs/show", status: :unprocessable_content
    end
  end
end
