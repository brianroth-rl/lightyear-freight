module Scoring
  # Compares the labels Claude gave one job with what really happened.
  #
  #   right           the right event, cause and quantity, or rightly nothing
  #   missed          something happened and Claude didn't report it
  #   invented        Claude reported something that didn't happen
  #   wrong_cause     the right event, blamed on the wrong party
  #   wrong_quantity  the right event and cause, with the wrong hours or days
  class LabelMarker
    def initialize(truth)
      @truth = truth
    end

    # events are the ones that passed AnswerCheck.
    def mark(events)
      match = events.find { |event| @truth && event["what"] == @truth["event"] }
      { "outcome" => outcome(match, events - [match]), "truth" => @truth, "found" => events }
    end

    private

    def outcome(match, extra)
      return "missed" if @truth && match.nil?
      return "invented" if extra.any?
      return "right" if @truth.nil?
      return "wrong_cause" unless right_cause?(match)

      same_quantity?(match) ? "right" : "wrong_quantity"
    end

    def right_cause?(match)
      match["cause"] == @truth["cause"] || (@truth["cause_debatable"] && match["cause"] == "unclear")
    end

    # Not every note gives a quantity, and some events don't have one.
    def same_quantity?(match)
      return true if @truth["quantity"].nil? || Labelling::AnswerCheck::TIMED.exclude?(@truth["event"])

      match["quantity"].present? && (match["quantity"] - @truth["quantity"]).abs < 0.01
    end
  end
end
