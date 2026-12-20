# The parts of a job that every prompt describes in the same way.
module JobFacts
  private

  def timeline_facts(job)
    job.events.sort_by { |event| [event.occurred_at, event.id] }.map do |event|
      { at: time(event.occurred_at), event: event.description }
    end
  end

  # Leaves out a note that is still being written.
  def note_facts(job)
    job.notes.select(&:persisted?).sort_by { |note| [note.recorded_at, note.id] }.map do |note|
      { id: note.id, source: note.source, written_by: note.author_name, at: time(note.recorded_at), text: note.body }
    end
  end

  def time(value)
    value.strftime("%Y-%m-%d %H:%M")
  end
end
