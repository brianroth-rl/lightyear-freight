class Job < ApplicationRecord
  belongs_to :customer
  belongs_to :pilot
  has_many :events, class_name: "JobEvent", dependent: :destroy
  has_many :notes, dependent: :destroy
  has_many :issues, dependent: :destroy
  has_many :reviews, dependent: :destroy
  has_one :invoice, dependent: :destroy

  enum :status, { scheduled: 0, in_transit: 1, delivered: 2, cancelled: 3 }

  validates :reference, presence: true, uniqueness: true
  validates :origin, :destination, :cargo, :promised_at, presence: true
  validates :mass_tonnes, :quoted_price, numericality: { only_integer: true, greater_than: 0 }
  validates :picked_up_at, presence: true, if: -> { in_transit? || delivered? }
  validates :delivered_at, presence: true, if: :delivered?
  validate :delivered_after_pickup

  # By date, not id, because older jobs can be added later.
  scope :newest_first, -> { order(promised_at: :desc, id: :desc) }

  # Keep this in step with #late?
  scope :late, -> { where.not(status: :cancelled).where("COALESCE(jobs.delivered_at, ?) > jobs.promised_at", Time.current) }

  # Delivered after the promised time, or still undelivered past it. Cancelled jobs are never late.
  def late?
    return false if cancelled?

    (delivered_at || Time.current) > promised_at
  end

  def to_param
    reference
  end

  private

  def delivered_after_pickup
    return if delivered_at.blank? || picked_up_at.blank? || delivered_at >= picked_up_at

    errors.add(:delivered_at, "can't be before pickup")
  end
end
