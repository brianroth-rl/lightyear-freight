module UnbilledCharges
  # Decides which of Claude's findings can be trusted enough to become issues.
  # A finding with a `problem` is shown behind the scenes but goes no further.
  class AnswerCheck
    Checked = Data.define(:note_id, :quote, :charge_type, :quantity, :explanation, :amount, :calculation, :problem) do
      def ok?
        problem.nil?
      end
    end

    def initialize(answer, job)
      @answer = answer
      @notes = job.notes.index_by(&:id)
    end

    def call
      seen = Set.new
      @answer.findings.map do |finding|
        checked = check(finding)
        checked = checked.with(problem: "Claude reported this charge type twice.") if checked.ok? && !seen.add?(checked.charge_type)
        checked
      end
    end

    private

    def check(finding)
      # The API can return an enum value in a different case.
      charge_type = finding.charge_type.to_s.downcase
      known = FeeSchedule::CHARGE_TYPES.include?(charge_type)
      price = FeeSchedule.price(charge_type, finding.quantity) if known && finding.quantity.positive?

      Checked.new(
        note_id: finding.note_id, quote: finding.quote, charge_type:, quantity: finding.quantity,
        explanation: finding.explanation, amount: price&.amount, calculation: price&.calculation,
        problem: problem_with(finding, known, price)
      )
    end

    def problem_with(finding, known, price)
      note = @notes[finding.note_id]
      return "That note isn't on this job." if note.nil?
      return "The quote isn't in the note." unless quoted?(finding.quote, note.body)
      return "That charge type doesn't exist." unless known
      return "The quantity has to be more than zero." if price.nil?

      "Inside the free allowance, so there is nothing to bill." if price.amount.zero?
    end

    def quoted?(quote, body)
      quote.present? && normalise(body).include?(normalise(quote))
    end

    # Forgives line breaks and curly quotation marks, but nothing else.
    def normalise(text)
      text.tr("‘’“”", "''\"\"").squish
    end
  end
end
