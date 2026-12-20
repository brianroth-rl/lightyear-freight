module Labelling
  # Turns Claude's answer into events, marking any that can't be trusted with a `problem`.
  class AnswerCheck
    TIMED = %w[waiting storage].freeze

    def initialize(answer, job)
      @answer = answer
      @notes = job.notes.index_by(&:id)
    end

    def call
      seen = Set.new
      @answer.events.map do |event|
        # The API can return an enum value in a different case.
        what = event.what.to_s.downcase
        cause = event.cause.to_s.downcase
        problem = problem_with(event, what, cause)
        problem ||= "Claude reported this twice." unless seen.add?(what)

        {
          "what" => what, "cause" => cause, "quantity" => (event.quantity if TIMED.include?(what)),
          "note_id" => event.note_id, "quote" => event.quote, "problem" => problem
        }
      end
    end

    private

    def problem_with(event, what, cause)
      note = @notes[event.note_id]
      return "That note isn't on this job." if note.nil?
      return "The quote isn't in the note." unless note.quoted?(event.quote)
      return "That type or cause doesn't exist." unless JobLabel::WHATS.include?(what) && JobLabel::CAUSES.include?(cause)

      "The quantity has to be more than zero." if TIMED.include?(what) && event.quantity && !event.quantity.positive?
    end
  end
end
