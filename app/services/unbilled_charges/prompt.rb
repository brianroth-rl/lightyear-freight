module UnbilledCharges
  # Builds what we send to Claude. The instructions are in app/prompts/find_unbilled_charges.md.erb.
  class Prompt
    TEMPLATE = Rails.root.join("app/prompts/find_unbilled_charges.md.erb")

    # Changes by itself whenever the instructions or the fee rules do.
    def self.version
      Digest::SHA256.hexdigest(instructions).first(8)
    end

    def self.instructions
      ERB.new(TEMPLATE.read, trim_mode: "-").result
    end

    def initialize(job)
      @job = job
    end

    delegate :instructions, to: :class

    def job_details
      "<job>\n#{JSON.pretty_generate(details)}\n</job>"
    end

    private

    include JobFacts

    attr_reader :job

    def details
      {
        reference: job.reference,
        customer: job.customer.name,
        pilot: job.pilot.name,
        ship: job.pilot.ship_name,
        cargo: job.cargo,
        route: "#{job.origin} to #{job.destination}",
        status: job.status,
        timeline: timeline_facts(job),
        notes: note_facts(job),
        invoice: invoice_details
      }
    end

    def invoice_details
      return charge_facts(job.invoice.lines) if job.invoice

      added = job.delivery_lines.reject(&:freight?)
      return "Not invoiced yet" unless job.in_progress? && added.any?

      { status: "Not invoiced yet", added_on_delivery: charge_facts(added) }
    end

    def charge_facts(charges)
      charges.map { |charge| { charge_type: charge.charge_type, description: charge.description, credits: charge.amount } }
    end
  end
end
