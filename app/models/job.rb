class Job < ApplicationRecord
  belongs_to :customer, class_name: "Account"
  # Jobs from before there were sellers have none.
  belongs_to :seller, class_name: "Account", optional: true
  belongs_to :pilot
  has_many :events, class_name: "JobEvent", dependent: :destroy
  has_many :notes, dependent: :destroy
  has_many :charges, class_name: "JobCharge", dependent: :destroy
  has_many :issues, dependent: :destroy
  has_one :auto_review, dependent: :destroy
  has_many :reviews, dependent: :destroy
  has_one :invoice, dependent: :destroy
  has_one :booking, dependent: :destroy

  enum :status, { scheduled: 0, in_transit: 1, delivered: 2, cancelled: 3 }

  validates :reference, presence: true, uniqueness: true
  validates :origin, :destination, :cargo, :promised_at, presence: true
  validates :mass_tonnes, :quoted_price, numericality: { only_integer: true, greater_than: 0 }
  # Only known if the job was booked by the number of items.
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :picked_up_at, presence: true, if: -> { in_transit? || delivered? }
  validates :delivered_at, presence: true, if: :delivered?
  validates :tariff_rate, numericality: { in: 0..100 }, allow_nil: true
  validates :tariff_amount, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, presence: { if: :tariff_rate }, allow_nil: true
  validates :docking_fee, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :seller_id, comparison: { other_than: :customer_id }, allow_nil: true
  validate :delivered_after_pickup

  # By date, not id, because older jobs can be added later.
  scope :newest_first, -> { order(promised_at: :desc, id: :desc) }

  # Keep this in step with #in_progress?
  scope :in_progress, -> { where(status: %i[scheduled in_transit]) }

  # Keep this in step with #late?
  scope :late, -> { where.not(status: :cancelled).where("COALESCE(jobs.delivered_at, ?) > jobs.promised_at", Time.current) }

  # Every star system we serve: the destinations, and anywhere else a job has been.
  def self.systems
    (Destination.pluck(:name) | distinct.pluck(:origin) | distinct.pluck(:destination)).sort
  end

  def self.next_reference
    latest = where("reference REGEXP '^LF-[0-9]+$'").maximum(Arel.sql("CAST(SUBSTRING(reference, 4) AS UNSIGNED)"))
    format("LF-%04d", latest.to_i + 1)
  end

  # Delivered after the promised time, or still undelivered past it. Cancelled jobs are never late.
  def late?
    return false if cancelled?

    (delivered_at || Time.current) > promised_at
  end

  # Includes a docked job, which stays in transit until it's delivered.
  def in_progress?
    scheduled? || in_transit?
  end

  # The other jobs this job's pilot has in transit. A pilot carries one at a time, but jobs picked
  # up before that rule can overlap.
  def pilot_carrying
    Job.in_transit.where(pilot_id:).where.not(id:).order(:picked_up_at, :id).to_a
  end

  # Gives a scheduled job to another pilot, with a note saying so. Returns :changed, :invalid, :too_heavy,
  # :too_late or :started.
  # The locks stop the pilot being changed while the job is being picked up, or their plan filling up meanwhile.
  def change_pilot(new_pilot)
    with_lock do
      next :started unless scheduled?

      Pilot.lock.find_by(id: new_pilot&.id)
      next :invalid if new_pilot.nil? || !new_pilot.active? || new_pilot == pilot
      next :too_heavy unless new_pilot.can_carry?(mass_tonnes)

      spot = placement_with(new_pilot)
      next :too_late unless in_time?(spot)

      body = "Pilot changed from #{pilot.name} to #{new_pilot.name}"
      spot.save_following
      update!(pilot: new_pilot, planned_pickup_at: spot.pickup_at, pilot_assigned_at: Time.current)
      notes.create!(source: :system_note, author_name: "System", body:)
      :changed
    end
  end

  # Where this job would fit in another pilot's plan.
  def placement_with(new_pilot, star_map: StarMap.new)
    PilotPlan.new(new_pilot, star_map:, except: self).place_job(origin, destination, travel_hours)
  end

  # Whether that is soon enough: by the promised time, or if the job is going to be late anyway, sooner than now.
  # Jobs booked before we kept the travel time aren't checked.
  def in_time?(placement)
    return true if travel_hours.nil? || placement.done_at <= promised_at

    expected = planned_stop.done_at
    expected > promised_at && placement.done_at < expected
  end

  # This job in its own pilot's plan, or nil if it isn't scheduled.
  def planned_stop
    @planned_stop ||= PilotPlan.new(pilot).stops.find { |stop| stop.job == self } if scheduled?
  end

  # When it should be delivered, as things stand. Nil if it isn't in progress.
  def expected_at
    return planned_stop&.done_at if scheduled?

    [picked_up_at + (travel_hours || PilotPlan::USUAL_HOURS).hours, Time.current].max if in_transit?
  end

  # The way there: as it was when the job was booked, or by today's lanes for jobs booked before we kept it.
  def travel_route(star_map = StarMap.new)
    return StarMap::Route.new(stops: route_stops, distance: distance_light_years) if route_stops

    star_map.route(origin, destination)
  end

  # What the star systems charge, fixed when the job was booked.
  def system_charges_total
    tariff_amount.to_i + docking_fee.to_i + transit_fees.to_a.sum(&:last)
  end

  # What the customer agreed to pay.
  def total_price
    quoted_price + system_charges_total
  end

  # What the invoice will list on delivery: the quoted price, the system charges and the charges added along the way.
  # Anything else, such as a docking wait, is left for a review to find.
  def delivery_lines
    freight = InvoiceLine.new(charge_type: :freight, description: "Freight, #{origin} to #{destination}", amount: quoted_price)
    [freight, tariff_line, *system_fee_lines, *charges.order(:id).map { |charge| InvoiceLine.new(charge.slice(:charge_type, :description, :amount)) }].compact
  end

  def create_delivery_invoice!(issued_on: Date.current)
    create_invoice!(
      number: reference.sub("LF", "INV"), issued_on:, due_on: issued_on + customer.payment_terms_days,
      lines: delivery_lines
    )
  end

  def to_param
    reference
  end

  # Lets the table sort by the route as it is shown: origin, then destination.
  ransacker :route do |parent|
    Arel::Nodes::NamedFunction.new("CONCAT_WS", [Arel::Nodes.build_quoted(" → "), parent.table[:origin], parent.table[:destination]])
  end

  # Jobs booked before we kept the distance get it from today's lanes. Keep this in step with #travel_route.
  ransacker(:distance, type: :integer) do
    star_map = StarMap.new
    cases = distinct.pluck(:origin, :destination).filter_map do |origin, destination|
      route = star_map.route(origin, destination)
      sanitize_sql(["WHEN jobs.origin = ? AND jobs.destination = ? THEN ?", origin, destination, route.distance]) if route
    end
    Arel.sql(cases.any? ? "COALESCE(jobs.distance_light_years, CASE #{cases.join(' ')} END)" : "jobs.distance_light_years")
  end

  # What the jobs table may be filtered and sorted by. Ransack refuses anything else.
  def self.ransackable_attributes(_auth_object = nil)
    %w[reference cargo origin destination status promised_at pilot_id seller_id route distance]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[customer pilot]
  end

  def self.ransackable_scopes(_auth_object = nil)
    %i[late]
  end

  private

  def tariff_line
    return unless tariff_amount.to_i.positive?

    InvoiceLine.new(charge_type: :tariff, description: "Tariff, #{destination}, #{SystemCharge.tariff_text(tariff_rate)}", amount: tariff_amount)
  end

  def system_fee_lines
    lines = []
    lines << InvoiceLine.new(charge_type: :system_docking_fee, description: "Docking fee, #{destination}", amount: docking_fee) if docking_fee
    if transit_fees.present?
      description = "Transit fees: #{transit_fees.map { |fee| fee.join(' ') }.join(', ')}".truncate(255)
      lines << InvoiceLine.new(charge_type: :transit_fee, description:, amount: transit_fees.sum(&:last))
    end
    lines
  end

  def delivered_after_pickup
    return if delivered_at.blank? || picked_up_at.blank? || delivered_at >= picked_up_at

    errors.add(:delivered_at, "can't be before pickup")
  end
end
