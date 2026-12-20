module Drafting
  # Builds what we send to Claude. The instructions are in app/prompts/draft_note.md.erb.
  class Prompt
    include JobFacts

    TEMPLATE = Rails.root.join("app/prompts/draft_note.md.erb")

    def initialize(note, step: nil)
      @note = note
      @job = note.job
      @step = step
    end

    def instructions
      TEMPLATE.read
    end

    def job_details
      "<job>\n#{JSON.pretty_generate(job_facts)}\n</job>\n\n<note_to_write>\n#{JSON.pretty_generate(note_to_write)}\n</note_to_write>"
    end

    private

    def job_facts
      {
        reference: @job.reference, status: @job.status, customer: @job.customer.name, contact: @job.customer.contact_name,
        pilot: @job.pilot.name, ship: @job.pilot.ship_name, cargo: @job.cargo, mass_tonnes: @job.mass_tonnes,
        route: "#{@job.origin} to #{@job.destination}", promised_at: time(@job.promised_at),
        timeline: timeline_facts(@job), notes: note_facts(@job)
      }
    end

    def note_to_write
      {
        from: @note.source, written_by: @note.author_name, now: time(Time.current),
        about: (@step ? { step: @step.description, at: @step.occurred_at && time(@step.occurred_at) } : "the job as it stands"),
        manager_typed: @note.body.presence
      }
    end
  end
end
