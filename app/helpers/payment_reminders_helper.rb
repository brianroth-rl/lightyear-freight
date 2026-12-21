module PaymentRemindersHelper
  REMINDER_BADGES = { "waiting" => "badge-warning", "sent" => "badge-success", "dismissed" => "badge-ghost", "withdrawn" => "badge-ghost" }.freeze

  # Such as "14 days".
  def reminder_stage(stage)
    pluralize(PaymentReminder::STAGES.fetch(stage), "day")
  end

  def reminder_badge(reminder)
    tag.span(reminder.status.humanize, class: "badge badge-soft #{REMINDER_BADGES.fetch(reminder.status)}")
  end

  def reminder_outcome(reminder)
    case reminder.status
    when "sent" then "Recorded as sent on #{stardate(reminder.decided_at)}."
    when "dismissed" then "Dismissed on #{stardate(reminder.decided_at)}."
    when "withdrawn"
      reminder.invoice.paid? ? "Withdrawn, because the invoice was paid." : "Withdrawn, because it was no longer the right reminder for this invoice."
    end
  end
end
