# For forms with a note in them, and a "Draft with Claude" button that fills it in.
module NoteDrafting
  extend ActiveSupport::Concern
  include LiveDrafting

  private

  def note_params
    params.require(:note).permit(:source, :author_name, :body)
  end

  def draft_note(note, page:, step: nil)
    show_draft(page:, fields: "notes/draft", box: "notes/live_body") { |box| Drafting::DraftNote.new(note, step:).call(box:) }
  end
end
