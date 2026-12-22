module Drafting
  # Asks Claude to write a note, and puts it in the note without saving it. Returns a Draft.
  # Anything already typed in the note is what happened. If there is nothing, Ruby may make something up.
  class DraftNote
    # `start_again` ignores what is in the note, because it is only the last draft.
    def initialize(note, step: nil, start_again: false, model: Rails.configuration.x.claude.model)
      @note = note
      @step = step
      @typed = note.body.presence unless start_again
      @model = model
    end

    # With a LiveBox, the text is shown there while Claude writes it.
    def call(box: nil)
      raise ClaudeCall::Failed, "Choose who the note is from first." if @note.usual_author.nil?

      @note.author_name = @note.usual_author if @note.author_name.blank?
      invented = InventedEvent.new(@note, step: @step).call unless @typed
      on_text = ->(json) { box.show(LiveBox.read(json, :note)) } if box
      result = ClaudeCall.new(Prompt.new(@note, step: @step, typed: @typed, invented:), model: @model, answer: Answer).call(on_text:)
      raise ClaudeCall::Failed, "Claude sent back an empty note. Try again." if result.answer.note.blank?

      @note.body = result.answer.note.strip
      Draft.new(cost_usd: result.cost_usd, invented:)
    end
  end
end
