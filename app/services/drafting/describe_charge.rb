module Drafting
  # Asks Claude to describe a charge, and puts the description in the line without saving it.
  # Returns the ClaudeCall result.
  class DescribeCharge
    def initialize(line, invoice, model: Rails.configuration.x.claude.model)
      @line = line
      @invoice = invoice
      @model = model
    end

    def call
      raise ClaudeCall::Failed, "Choose the type of charge first." if FeeSchedule::CHARGE_TYPES.exclude?(@line.charge_type)

      result = ClaudeCall.new(ChargePrompt.new(@line, @invoice), model: @model, answer: DescriptionAnswer).call
      description = result.answer.description.squish
      raise ClaudeCall::Failed, "Claude sent back an empty description. Try again." if description.blank?

      @line.description = description.truncate(255)
      result
    end
  end
end
