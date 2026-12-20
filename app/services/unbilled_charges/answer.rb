module UnbilledCharges
  # The shape Claude's answer has to take. The SDK turns this into a JSON schema.
  class Answer < Anthropic::BaseModel
    class Finding < Anthropic::BaseModel
      required :quote, String
      required :note_id, Integer
      required :explanation, String
      required :charge_type, Anthropic::EnumOf[*FeeSchedule::CHARGE_TYPES.map(&:to_sym)]
      required :quantity, Float
    end

    required :findings, Anthropic::ArrayOf[Finding]
  end
end
