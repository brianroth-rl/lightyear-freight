module Labelling
  # The shape Claude's answer has to take. The SDK turns this into a JSON schema.
  class Answer < Anthropic::BaseModel
    class Event < Anthropic::BaseModel
      required :quote, String
      required :note_id, Integer
      required :what, Anthropic::EnumOf[*JobLabel::WHATS.map(&:to_sym)]
      required :cause, Anthropic::EnumOf[*JobLabel::CAUSES.map(&:to_sym)]
      required :quantity, Float, nil?: true
    end

    required :events, Anthropic::ArrayOf[Event]
  end
end
