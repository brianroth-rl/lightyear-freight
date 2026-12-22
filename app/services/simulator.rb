# Makes jobs get booked, leave, get delivered and get paid for, from one moment to another. It takes one event at a time, in the order they
# happen, and saves each as it goes. What happens next is always worked out from what is in the database, and each job's
# luck is fixed by its number, so stopping halfway or running it again changes nothing.
#
# Nothing is dated before `from`: that time is over, and what a person has done since can't be undone.
class Simulator
  # After a long break, deliveries from before this don't get an automatic review, because those cost money.
  REVIEW_WITHIN = 2.hours

  Event = Data.define(:at, :name, :record)

  def initialize(from:, to:, switched_on_at: from)
    @from = from
    @to = to
    @switched_on_at = switched_on_at
    @star_map = StarMap.new
    @counts = { pickups: 0, deliveries: 0, payments: 0, new_jobs: 0 }
    @problems = []
    @new_job = NewJob.new(star_map: @star_map)
  end

  # Returns how many of each thing happened, and anything that went wrong.
  def call
    @steps = Pilot.order(:id).index_with { |pilot| next_step(pilot) }
    @bookings = @steps.keys.index_with { |pilot| booking(pilot) }
    @payments = Invoice.unpaid.includes(:payment_reminders).order(:id).filter_map { |invoice| payment(invoice) }
    while (event = next_event) && event.at <= @to
      happen(event)
    end
    { **@counts, problem: @problems.join("\n").presence }
  end

  private

  def happen(event)
    case event.name
    when "pay" then pay(event)
    when "book" then book(event)
    else take_step(event)
    end
  end

  # The first one listed goes first if several happen at the same minute.
  def next_event
    [*@steps.values.compact, *@bookings.values.compact, *@payments].each_with_index.min_by { |event, index| [event.at, index] }&.first
  end

  def next_step(pilot)
    carrying = pilot.jobs.in_transit.includes(:events, :customer, :seller, :pilot).order(:id).to_a
    return carrying.map { |job| step_on_the_way(job) }.min_by(&:at) if carrying.any?
    return unless pilot.active?

    stop = PilotPlan.new(pilot, star_map: @star_map, now: @from).stops.first
    event(stop.pickup_at, "pick_up", stop.job) if stop
  end

  def step_on_the_way(job)
    name, at = Trip.new(job).next_step
    event(at, name, job)
  end

  def booking(pilot)
    at = @new_job.due_at(pilot)
    event(at, "book", pilot) if at
  end

  def payment(invoice)
    at = Payment.new(invoice, since: @switched_on_at).at
    event(at, "pay", invoice) if at
  end

  def event(at, name, record)
    Event.new(at: [at, @from].max.change(sec: 0), name:, record:)
  end

  def take_step(event)
    job = event.record
    trip = Trip.new(job)
    step = JobStep.new(job, event.name, occurred_at: event.at, note: trip.note_for(event.name, event.at), invoiced_on: event.at.to_date)
    saved = Job.transaction { step.save && (trip.finish(event.name, event.at) || true) }
    return give_up_on(job, step) unless saved

    count(event)
    plan_next(job.pilot)
    after_delivery(job, event) if event.name == "deliver"
  end

  # The rest of the simulation carries on, and this is tried again next time.
  def give_up_on(job, step)
    @problems << "#{job.reference}: #{step.label}. #{step.errors.full_messages.to_sentence}"
    @steps[job.pilot] = @bookings[job.pilot] = nil
  end

  def book(event)
    pilot = event.record
    return @bookings[pilot] = nil unless @new_job.book(pilot, event.at)

    count(event)
    plan_next(pilot)
  end

  def plan_next(pilot)
    @steps[pilot] = next_step(pilot)
    @bookings[pilot] = booking(pilot)
  end

  def after_delivery(job, event)
    new_payment = payment(job.invoice)
    @payments << new_payment if new_payment
    AutoReview.schedule(job) if event.at >= @to - REVIEW_WITHIN
  end

  def pay(event)
    @payments.delete(event)
    invoice = event.record
    paid = invoice.with_lock { !invoice.paid? && invoice.update!(paid_on: event.at.to_date) }
    count(event) if paid
  end

  def count(event)
    counted = { "pick_up" => :pickups, "deliver" => :deliveries, "pay" => :payments, "book" => :new_jobs }[event.name]
    @counts[counted] += 1 if counted
  end
end
