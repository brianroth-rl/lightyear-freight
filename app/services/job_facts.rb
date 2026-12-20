# The parts of a job that every prompt describes in the same way.
module JobFacts
  private

  def timeline_facts(job)
    job.events.sort_by { |event| [event.occurred_at, event.id] }.map do |event|
      { at: time(event.occurred_at), event: event.description }
    end
  end

  # What drafts are based on.
  def job_summary(job)
    {
      reference: job.reference, status: job.status, customer: job.customer.name, contact: job.customer.contact_name,
      pilot: job.pilot.name, ship: job.pilot.ship_name, cargo: job.cargo, mass_metric_tons: job.mass_tonnes,
      route: "#{job.origin} to #{job.destination}", promised_at: time(job.promised_at),
      timeline: timeline_facts(job), notes: note_facts(job)
    }
  end

  # Leaves out the app's own notes, and a note that is still being written.
  def note_facts(job)
    job.notes.select(&:persisted?).reject(&:system_note?).sort_by { |note| [note.recorded_at, note.id] }.map do |note|
      { id: note.id, source: note.source, written_by: note.author_name, at: time(note.recorded_at), text: note.body }
    end
  end

  def time(value)
    value.strftime("%Y-%m-%d %H:%M")
  end
end
