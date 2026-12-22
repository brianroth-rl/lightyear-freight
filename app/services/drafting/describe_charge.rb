module Drafting
  # Asks Claude to describe a charge, and puts the description in the line without saving it.
  # Returns a Draft.
  class DescribeCharge
    def initialize(line, invoice, model: Rails.configuration.x.claude.model)
      @line = line
      @invoice = invoice
      @model = model
    end

    # With a LiveBox, the text is shown there while Claude writes it.
    def call(box: nil)
      raise ClaudeCall::Failed, "Choose the type of charge first." if FeeSchedule::CHARGE_TYPES.exclude?(@line.charge_type)

      on_text = ->(json) { box.show(LiveBox.read(json, :description)) } if box
      result = ClaudeCall.new(ChargePrompt.new(@line, @invoice), model: @model, answer: DescriptionAnswer).call(on_text:)
      description = result.answer.description.squish
      raise ClaudeCall::Failed, "Claude sent back an empty description. Try again." if description.blank?

      @line.description = description.truncate(255)
      Draft.new(cost_usd: result.cost_usd)
    end
  end
end
