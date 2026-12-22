module Drafting
  # Asks Claude to write a note, and puts it in the note without saving it. Returns the ClaudeCall result.
  # Anything already typed in the note is used as the starting point.
  class DraftNote
    def initialize(note, step: nil, model: Rails.configuration.x.claude.model)
      @note = note
      @step = step
      @model = model
    end

    # With a LiveBox, the text is shown there while Claude writes it.
    def call(box: nil)
      raise ClaudeCall::Failed, "Choose who the note is from first." if @note.usual_author.nil?

      @note.author_name = @note.usual_author if @note.author_name.blank?
      on_text = ->(json) { box.show(LiveBox.read(json, :note)) } if box
      result = ClaudeCall.new(Prompt.new(@note, step: @step), model: @model, answer: Answer).call(on_text:)
      raise ClaudeCall::Failed, "Claude sent back an empty note. Try again." if result.answer.note.blank?

      @note.body = result.answer.note.strip
      result
    end
  end
end
