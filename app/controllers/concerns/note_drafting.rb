# For forms with a note in them: the "Draft with Claude" button fills in the note and shows the form
# again. Nothing is saved until the manager saves it.
module NoteDrafting
  extend ActiveSupport::Concern

  private

  def note_params
    params.require(:note).permit(:source, :author_name, :body)
  end

  def draft_note(note, page:, step: nil)
    @draft = Drafting::DraftNote.new(note, step:).call
    render page
  rescue ClaudeCall::Failed => e
    @draft_error = e.message
    render page, status: :unprocessable_entity
  end
end
