module Labelling
  # Builds what we send to Claude. The instructions are in app/prompts/label_notes.md.erb.
  class Prompt
    include JobFacts

    TEMPLATE = Rails.root.join("app/prompts/label_notes.md.erb")

    # Changes by itself whenever the instructions do, which makes every label out of date.
    def self.version
      Digest::SHA256.hexdigest(instructions).first(8)
    end

    def self.instructions
      TEMPLATE.read
    end

    attr_reader :job_details

    delegate :instructions, to: :class

    # Reads the job straight away, so the prompt can then be sent from another thread.
    def initialize(job)
      details = {
        reference: job.reference, customer: job.customer.name, pilot: job.pilot.name, ship: job.pilot.ship_name,
        cargo: job.cargo, route: "#{job.origin} to #{job.destination}",
        timeline: timeline_facts(job), notes: note_facts(job)
      }
      @job_details = "<job>\n#{JSON.pretty_generate(details)}\n</job>"
    end
  end
end
