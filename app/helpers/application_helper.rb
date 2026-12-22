module ApplicationHelper
  RULE_RUN_REASONS = { "change" => ", after a change", "schedule" => ", on schedule", "startup" => ", when the app started" }.freeze

  # Such as "Simulation: ran 12 minutes ago. 1 pickup, 2 deliveries, 1 payment."
  def simulation_status(simulation)
    return "Simulation: off." unless simulation.enabled?
    return "Simulation: on. It runs every hour, on the hour." unless simulation.run_yet?

    counts = { "pickup" => simulation.pickups, "delivery" => simulation.deliveries, "payment" => simulation.payments, "new job" => simulation.new_jobs }
    done = counts.select { |_, count| count.positive? }.map { |noun, count| pluralize(count, noun) }
    late = " It should run every hour." if simulation.overdue?
    "Simulation: ran #{time_ago_in_words(simulation.simulated_through)} ago. #{done.any? ? done.join(', ') : 'Nothing happened'}.#{late}"
  end

  # Only decoration, because the words beside it say the same.
  def status_light(on:, stopped: false)
    colour = if stopped then "status-warning"
             elsif on then "status-success"
             else "bg-base-content/40"
             end
    tag.span(class: "status shrink-0 #{colour}", aria: { hidden: true })
  end

  def last_rule_run(run)
    return "Rules not run yet" if run.nil?

    "Rules last run #{time_ago_in_words(run.created_at)} ago#{RULE_RUN_REASONS[run.started_by]}"
  end

  JOB_STATUS_BADGES = {
    "scheduled" => "badge-secondary",
    "in_transit" => "badge-info",
    "delivered" => "badge-success",
    "cancelled" => "badge-ghost"
  }.freeze

  ISSUE_KINDS = {
    "late_job" => ["Late delivery", "badge-warning"],
    "at_risk" => ["At risk", "badge-secondary"],
    "overdue_invoice" => ["Past due invoice", "badge-error"],
    "missing_invoice" => ["Uninvoiced delivery", "badge-info"],
    "unbilled_charge" => ["Omitted charge", "badge-accent"]
  }.freeze

  def issue_kind_badge(issue)
    label, colour = ISSUE_KINDS.fetch(issue.kind)
    tag.span(label, class: "badge badge-soft whitespace-nowrap #{colour}")
  end

  # Money, with the Star Wars credit symbol in front. Screen readers hear "1,200 credits".
  def credits(amount)
    number = safe_join([("-" if amount.negative?), credit_symbol, number_with_delimiter(amount.abs)].compact)
    tag.span(safe_join([number, tag.span(" credits", class: "sr-only")]), class: "relative whitespace-nowrap")
  end

  # Saved text such as "7 × 150 cr", with its amounts shown the same way.
  def with_credit_symbols(text)
    parts = text.to_s.split(/(\d+ cr\b)/)
    safe_join(parts.map { |part| part.match?(/\A\d+ cr\z/) ? credits(part.to_i) : part })
  end

  # The symbol isn't in Unicode, so it's drawn here. It takes the size and colour of the text around it.
  def credit_symbol
    tag.svg(tag.path(d: "M0 3H7.4L2 10.4M1.8 0V5.2M4 0V5.2"),
            viewBox: "0 0 8.4 10.8", class: "mr-[0.15em] inline-block h-[0.8em] w-auto align-[-0.04em]",
            fill: "none", stroke: "currentColor", "stroke-width": 1.2, aria: { hidden: true })
  end

  def job_status_badge(job)
    tag.span(job.status.humanize, class: "badge badge-soft whitespace-nowrap #{JOB_STATUS_BADGES.fetch(job.status)}")
  end

  def late_badge(job)
    tag.span("Late", class: "badge badge-soft badge-error") if job.late?
  end

  def invoice_badge(invoice)
    return tag.span("Paid", class: "badge badge-soft badge-success") if invoice.paid?
    return tag.span("Past due", class: "badge badge-soft badge-error") if invoice.overdue?

    tag.span("Unpaid", class: "badge badge-soft badge-warning")
  end

  def stardate(time)
    time ? time.strftime("%-d %b %Y, %H:%M") : "Not yet"
  end

  def short_date(date)
    date.strftime("%-d %b %Y")
  end

  # Text that may mention an invoice, with the invoice's number turned into a link. A block can
  # format the rest of the text.
  def with_invoice_link(text, number, &format)
    format ||= :itself.to_proc
    return format.call(text) if number.blank?

    parts = text.to_s.split(/(\b#{Regexp.escape(number)}\b)/)
    safe_join(parts.map { |part| part == number ? link_to(part, invoice_path(part), class: "link") : format.call(part) })
  end

  # A note that the app wrote, with its amount and invoice number shown as they are everywhere else.
  def system_note_text(note, invoice)
    with_invoice_link(note.body, invoice&.number) { |part| with_credit_symbols(part) }
  end

  # A page's heading, with the same words above it in Aurebesh. The stylesheet draws those, so they are never read out or copied.
  def page_title(text)
    tag.h1(text, class: "page-title", data: { aurebesh: text })
  end

  def nav_link(text, path, active:)
    link_to text, path, class: class_names("nav-aurebesh", "menu-active": active), aria: { current: ("page" if active) }, data: { aurebesh: text }
  end

  def percent(value)
    "#{number_with_precision(value, precision: 1, strip_insignificant_zeros: true)}%"
  end
end
