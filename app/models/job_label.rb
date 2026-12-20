# What Claude says happened on a job, taken from its notes. Each event is a hash: what, cause,
# quantity, note_id, quote and problem. An event with a problem failed Ruby's checks and is
# kept only to be looked at.
class JobLabel < ApplicationRecord
  WHATS = %w[waiting redelivery special_handling storage].freeze
  CAUSES = %w[customer station us unclear].freeze

  belongs_to :job

  validates :model, :prompt_version, :notes_digest, presence: true

  # Delivered jobs with notes that have no label, or whose notes or prompt have changed since.
  def self.jobs_to_label
    version = Labelling::Prompt.version
    Job.delivered.where(id: Note.written.select(:job_id)).includes(:label, :customer, :pilot, :notes, :events).order(:id)
       .reject { |job| job.label&.current?(job, version) }
  end

  # Skips the app's own notes, and the blank note behind the job page's form.
  def self.digest(job)
    Digest::SHA256.hexdigest(job.notes.select(&:persisted?).reject(&:system_note?).sort_by(&:id).map { |note| [note.id, note.body] }.to_json)
  end

  def current?(job, version = Labelling::Prompt.version)
    prompt_version == version && notes_digest == self.class.digest(job)
  end

  def accepted_events
    events.select { |event| event["problem"].nil? }
  end
end
