module Drafting
  # Builds what we send to Claude. The instructions are in app/prompts/describe_charge.md.erb.
  class ChargePrompt
    include JobFacts

    TEMPLATE = Rails.root.join("app/prompts/describe_charge.md.erb")

    def initialize(line, invoice)
      @line = line
      @invoice = invoice
    end

    def instructions
      TEMPLATE.read
    end

    def job_details
      "<job>\n#{JSON.pretty_generate(job_summary(@invoice.job))}\n</job>\n\n<charge>\n#{JSON.pretty_generate(charge)}\n</charge>"
    end

    private

    def charge
      {
        type: @line.charge_type, our_rule: FeeSchedule.rules.fetch(@line.charge_type), amount_in_credits: @line.amount,
        manager_typed: @line.description.presence, already_on_the_invoice: @invoice.lines.map(&:description)
      }
    end
  end
end
