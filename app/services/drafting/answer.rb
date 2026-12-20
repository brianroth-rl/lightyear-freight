module Drafting
  # The shape Claude's answer has to take. The SDK turns this into a JSON schema.
  class Answer < Anthropic::BaseModel
    required :note, String
  end
end
