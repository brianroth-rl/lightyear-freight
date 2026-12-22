# For forms with a note in them, and a "Draft with Claude" button that fills it in.
module NoteDrafting
  extend ActiveSupport::Concern
  include LiveDrafting

  private

  def note_params
    params.require(:note).permit(:source, :author_name, :body)
  end

  def draft_note(note, page:, step: nil)
    show_draft(page:, fields: "notes/draft", box: "notes/live_body") { |box| Drafting::DraftNote.new(note, step:, start_again: last_draft?(note.body)).call(box:) }
  end

  # Whether the note is still the draft that Claude wrote, so asking again should give a new one.
  def last_draft?(body)
    params[:last_draft].present? && params[:last_draft].squish == body.to_s.squish
  end
end
