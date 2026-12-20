module Drafting
  # The shape Claude's answer has to take. The SDK turns this into a JSON schema.
  class DescriptionAnswer < Anthropic::BaseModel
    required :description, String
  end
end
