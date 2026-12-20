# A job that is being put together. It can be saved half finished, and becomes a job when it's booked.
class Booking < ApplicationRecord
  FIELDS = %w[customer_id cargo mass_tonnes origin destination promised_at pilot_id quoted_price].freeze
  NAMES = { "mass_tonnes" => "Weight", "quoted_price" => "Price", "promised_at" => "Promised time" }.freeze

  belongs_to :customer, optional: true
  belongs_to :pilot, optional: true
  belongs_to :job, optional: true

  enum :status, { open: 0, booked: 1, discarded: 2 }

  normalizes :cargo, :origin, :destination, with: ->(text) { text.squish.presence }

  # Somebody has filled something in.
  scope :started, -> { where.not(FIELDS.index_with(nil)) }

  # Whatever is filled in has to make sense, even in a booking saved for later.
  validates :cargo, length: { maximum: 255 }
  validates :mass_tonnes, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 100_000 }, allow_nil: true
  validates :quoted_price, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 10_000_000 }, allow_nil: true
  validates :customer, presence: true, unless: -> { customer_id.nil? }
  validates :pilot, presence: true, unless: -> { pilot_id.nil? }
  validates :origin, :destination, inclusion: { in: ->(_) { Job.systems }, message: "isn't a system we serve" }, allow_nil: true
  validate :goes_somewhere
  # Time passes and pilots go on leave, so these are checked again when the job is booked.
  validate :promised_in_the_future, if: -> { promised_at && (promised_at_changed? || validation_context == :book) }
  validate :pilot_is_active, if: -> { pilot && (pilot_id_changed? || validation_context == :book) }

  validates :customer, :pilot, :cargo, :mass_tonnes, :origin, :destination, :promised_at, :quoted_price, presence: true, on: :book

  # Error messages start with these names, which match the form.
  def self.human_attribute_name(attribute, options = {})
    NAMES[attribute.to_s] || super
  end

  # Creates the job. Returns :booked, :invalid or :closed.
  # The lock stops a double click from booking two jobs.
  def book
    transaction do
      next :closed unless self.class.lock.find(id).open?
      next :invalid unless valid?(:book)

      job = Job.create!(
        reference: Job.next_reference, customer:, pilot:, cargo:, mass_tonnes:, origin:, destination:, promised_at:, quoted_price:
      )
      update!(job:, status: :booked)
      :booked
    end
  end

  def suggested_price
    SuggestedPrice.for(mass_tonnes) if mass_tonnes.to_i.positive?
  end

  private

  def goes_somewhere
    errors.add(:destination, "has to be different from the origin") if origin.present? && origin == destination
  end

  def promised_in_the_future
    errors.add(:promised_at, "has to be in the future") unless promised_at.future?
  end

  def pilot_is_active
    errors.add(:pilot, "is #{pilot.status.humanize(capitalize: false)}") unless pilot.active?
  end
end
