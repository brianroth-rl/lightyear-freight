module ApplicationHelper
  JOB_STATUS_BADGES = {
    "scheduled" => "badge-secondary",
    "in_transit" => "badge-info",
    "delivered" => "badge-success",
    "cancelled" => "badge-ghost"
  }.freeze

  ISSUE_KINDS = {
    "late_job" => ["Late job", "badge-warning"],
    "overdue_invoice" => ["Overdue invoice", "badge-error"],
    "missing_invoice" => ["Not invoiced", "badge-info"],
    "unbilled_charge" => ["Unbilled charge", "badge-accent"]
  }.freeze

  def issue_kind_badge(issue)
    label, colour = ISSUE_KINDS.fetch(issue.kind)
    tag.span(label, class: "badge badge-soft whitespace-nowrap #{colour}")
  end

  def credits(amount)
    "#{number_with_delimiter(amount)} cr"
  end

  def job_status_badge(job)
    tag.span(job.status.humanize, class: "badge badge-soft whitespace-nowrap #{JOB_STATUS_BADGES.fetch(job.status)}")
  end

  def late_badge(job)
    tag.span("Late", class: "badge badge-soft badge-error") if job.late?
  end

  def invoice_badge(invoice)
    return tag.span("Paid", class: "badge badge-soft badge-success") if invoice.paid?
    return tag.span("Overdue", class: "badge badge-soft badge-error") if invoice.overdue?

    tag.span("Unpaid", class: "badge badge-soft badge-warning")
  end

  def stardate(time)
    time ? time.strftime("%-d %b %Y, %H:%M") : "Not yet"
  end

  def short_date(date)
    date.strftime("%-d %b %Y")
  end

  def nav_link(text, path, active:)
    link_to text, path, class: class_names("menu-active": active), aria: { current: ("page" if active) }
  end
end
