class Note < ApplicationRecord
  belongs_to :job

  enum :source, { pilot: 0, dispatcher: 1, customer_call: 2, system_note: 3 }, validate: true

  # Notes written by people. The app writes the others itself, so they are kept from Claude:
  # they say what we did, not what happened on the job.
  scope :written, -> { where.not(source: :system_note) }

  def self.written_sources
    sources.keys - ["system_note"]
  end

  before_validation { self.recorded_at ||= Time.current }

  validates :author_name, :body, :recorded_at, presence: true
  validates :body, length: { maximum: 5_000 }

  scope :chronological, -> { order(:recorded_at, :id) }

  # Whether the words really are in this note. Forgives line breaks and curly quotation marks,
  # but nothing else.
  def quoted?(quote)
    quote.present? && plain(body).include?(plain(quote))
  end

  # Who normally writes this kind of note.
  def usual_author
    case source
    when "pilot" then job.pilot.name
    when "dispatcher" then "Dispatch desk"
    when "customer_call" then job.customer.contact_name
    end
  end

  private

  def plain(text)
    text.tr("‘’“”", "''\"\"").squish
  end
end
