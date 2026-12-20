module PricingHelper
  CHECKS = {
    enough_jobs: "At least #{Pricing::MINIMUM_JOBS} delivered jobs",
    high_excess: "Excess is at least #{Pricing::MINIMUM_EXCESS_PERCENT}% of freight revenue",
    several_costly_jobs: "At least #{Pricing::MINIMUM_COSTLY_JOBS} jobs cost more than expected",
    not_one_disaster: "Still at least #{Pricing::MINIMUM_EXCESS_PERCENT}% without the most expensive job"
  }.freeze

  CAUSES = { "customer" => "The customer", "station" => "The station", "unknown" => "Not known" }.freeze

  def pricing_badge(figures)
    label, colour =
      if figures.fix_billing? then ["Fix our billing", "badge-warning"]
      elsif figures.flagged? then ["Stands out", "badge-error"]
      else ["Not flagged", "badge-ghost"]
      end
    tag.span(label, class: "badge badge-soft whitespace-nowrap #{colour}")
  end

  # A place used mostly by one customer can't be told apart from that customer.
  def destination_badge(entry)
    return unless entry.figures.flagged?
    return pricing_badge(entry.figures) if entry.main_customer.nil?

    tag.span("Mostly one customer", class: "badge badge-soft badge-info whitespace-nowrap")
  end

  def whole_credits(amount)
    credits(amount.round)
  end

  def percent(value)
    "#{number_with_precision(value, precision: 1, strip_insignificant_zeros: true)}%"
  end

  def check_value(check)
    check.name.in?(%i[high_excess not_one_disaster]) ? percent(check.value) : pluralize(check.value, "job")
  end

  def excess_or_dash(figures)
    figures.rows.empty? ? "No jobs" : percent(figures.excess_percent)
  end

  def label_names(events)
    events.map { |event| "#{event['what'].humanize} (#{label_details(event)})" }.join("; ").presence || "Nothing in the notes"
  end
end
