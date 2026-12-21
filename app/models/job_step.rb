# One step in a job's life, such as arriving: it changes the job, adds to the timeline and saves
# the note that goes with it, all together or not at all. Delivering also creates the invoice.
class JobStep
  include ActiveModel::Model

  Step = Data.define(:label, :event, :description, :note_required)

  STEPS = {
    "pick_up" => Step.new(label: "Pick up", event: :picked_up, description: "Loaded at %<origin>s", note_required: false),
    "delay" => Step.new(label: "Report a delay", event: :delayed, description: "Running behind schedule", note_required: true),
    "arrive" => Step.new(label: "Arrive", event: :arrived, description: "Arrived at %<destination>s", note_required: false),
    "dock" => Step.new(label: "Dock", event: :docked, description: "Docked at %<destination>s", note_required: false),
    "deliver" => Step.new(label: "Deliver", event: :delivered, description: "Delivered and signed for", note_required: false),
    "cancel" => Step.new(label: "Cancel job", event: :cancelled, description: "Cancelled", note_required: true)
  }.freeze

  attr_reader :job, :name, :occurred_at, :note

  delegate :label, :note_required, to: :step

  validates :occurred_at, presence: true
  validate :step_still_applies, :time_makes_sense, :note_is_usable
  validate :pilot_is_free, if: -> { name == "pick_up" }

  # Error messages start with this instead of "Occurred at".
  def self.human_attribute_name(attribute, options = {})
    attribute.to_s == "occurred_at" ? "The time" : super
  end

  # The names of the steps a job can take now, most likely first. Docking can be skipped, because
  # pilots often forget to log it.
  def self.available_for(job)
    return %w[pick_up cancel] if job.scheduled?
    return [] unless job.in_transit?

    logged = job.events.map(&:kind)
    return %w[arrive delay] if logged.exclude?("arrived")

    logged.include?("docked") ? %w[deliver] : %w[dock deliver]
  end

  def initialize(job, name, occurred_at: Time.current, note: {})
    @job = job
    @name = name
    @occurred_at = to_minute(occurred_at)
    source = name == "cancel" ? :dispatcher : :pilot
    @note = Note.new({ job:, source: }.merge(note))
    @note.author_name = @note.usual_author if @note.author_name.nil?
  end

  def description
    format(step.description, origin: job.origin, destination: job.destination)
  end

  def available?
    self.class.available_for(job).include?(name)
  end

  # Locks the job, so a double click can't record the same step twice. A pickup locks the pilot too,
  # so two of their jobs can't be picked up at the same moment.
  def save
    job.with_lock do
      Pilot.lock.find(job.pilot_id) if name == "pick_up"
      next false unless valid?

      job.update!(job_changes)
      job.events.create!(kind: step.event, description:, occurred_at:)
      note.save! if note.body.present?
      job.create_delivery_invoice! if name == "deliver" && job.invoice.nil?
      true
    end
  end

  private

  def step
    STEPS.fetch(name)
  end

  def job_changes
    case name
    when "pick_up" then { status: :in_transit, picked_up_at: occurred_at }
    when "deliver" then { status: :delivered, delivered_at: occurred_at }
    when "cancel" then { status: :cancelled }
    else {}
    end
  end

  # The date and time picker works in whole minutes.
  def to_minute(time)
    time = Time.zone.parse(time) if time.is_a?(String)
    time&.change(sec: 0)
  rescue ArgumentError
    nil
  end

  def step_still_applies
    errors.add(:base, "This job has moved on, so that step no longer applies") unless available?
  end

  def time_makes_sense
    return if occurred_at.nil?

    errors.add(:occurred_at, "can't be in the future") if occurred_at.future?
    previous = [job.picked_up_at, *job.events.map(&:occurred_at)].compact.max
    return if previous.nil? || occurred_at >= previous.change(sec: 0)

    errors.add(:occurred_at, "can't be before the last thing on the timeline (#{previous.strftime('%-d %b %Y, %H:%M')})")
  end

  # A pilot has one ship, so they carry one job at a time. That includes the past: a pickup can't be
  # recorded for a time when they were still delivering something else.
  def pilot_is_free
    carrying = job.pilot_carrying
    if carrying.any?
      errors.add(:base, "#{job.pilot.name} is already carrying #{carrying.map(&:reference).to_sentence}")
    elsif occurred_at && (previous = last_delivery) && previous.delivered_at.change(sec: 0) > occurred_at
      errors.add(:occurred_at, "can't be before #{job.pilot.name} delivered #{previous.reference} " \
                               "(#{previous.delivered_at.strftime('%-d %b %Y, %H:%M')})")
    end
  end

  def last_delivery
    Job.delivered.where(pilot_id: job.pilot_id).where.not(id: job.id).order(:delivered_at).last
  end

  def note_is_usable
    return if note.body.blank? && !note_required
    return if note.valid?

    note.errors.each { |error| errors.add(:base, "Note: #{error.full_message}") }
  end
end
