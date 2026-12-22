module JobsHelper
  # Links to the same filters with another status.
  def jobs_with_status_path(status)
    jobs_path(status:, q: request.query_parameters["q"].presence)
  end

  # Each tab on a job's page, with its label.
  def job_tabs(job)
    lines = job_invoice_lines(job)
    total = " (#{number_with_delimiter(lines.sum(&:amount))})" if lines.any?
    reviews = job.reviews.size
    { "activity" => "Activity", "invoice" => "Invoice#{total}", "reviews" => "Reviews#{" (#{reviews})" if reviews.positive?}" }
  end

  # What is on the invoice, or will be so far. A job that was cancelled only has the charges nobody has billed.
  def job_invoice_lines(job)
    lines = job.invoice ? job.invoice.lines.sort_by(&:id) : job.delivery_lines
    basic, additional = lines.partition { |line| line.freight? || line.tariff? }
    job.invoice || job.in_progress? ? basic + additional : additional
  end

  # The facts in the summary, in groups. Those without a value are left out.
  def job_facts(job, route)
    { "Trip" => trip_facts(job, route), "Cargo" => cargo_facts(job), "Pilot" => pilot_facts(job) }
  end

  # The timeline and the notes, in the order things happened.
  def job_activity(job)
    events = job.events.map { |event| [event.occurred_at, 0, event.id, event] }
    notes = job.notes.select(&:persisted?).map { |note| [note.recorded_at, 1, note.id, note] }
    (events + notes).sort_by { |entry| entry.first(3) }.map(&:last)
  end

  private

  def trip_facts(job, route)
    expected = job.expected_at
    late = expected && expected > job.promised_at
    [
      ["Route", route_with_link(job)],
      ["Distance", route && "#{light_years(route.distance)} light-years"],
      ["Travel time", job.travel_hours && "About #{StarMap.days(job.travel_hours)}"],
      ["Planned pickup", job.planned_stop && stardate(job.planned_stop.pickup_at)],
      ["Picked up", job.picked_up_at && stardate(job.picked_up_at)],
      ["Promised", stardate(job.promised_at)],
      ["Delivery expected", expected && tag.span(stardate(expected), class: ("text-warning" if late))],
      ["Delivered", job.delivered_at && stardate(job.delivered_at)]
    ]
  end

  def cargo_facts(job)
    [
      ["Item", job.cargo], ["Quantity", job.quantity && number_with_delimiter(job.quantity)],
      ["Mass", pluralize(job.mass_tonnes, "metric ton")], ["Quoted", credits(job.quoted_price)], ["Tariff", job_tariff(job)]
    ]
  end

  def pilot_facts(job)
    [
      ["Name", link_to(job.pilot.name, pilot_path(job.pilot), class: "link")], ["Ship", job.pilot.ship_name],
      ["Empty flight first", job.planned_stop && empty_flight(job.planned_stop)]
    ]
  end
end
