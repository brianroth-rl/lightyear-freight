module PilotsHelper
  PILOT_STATUS_BADGES = { "active" => "badge-success", "on_leave" => "badge-info", "grounded" => "badge-error" }.freeze

  def pilot_status_badge(pilot)
    tag.span(pilot.status.humanize, class: "badge badge-soft whitespace-nowrap #{PILOT_STATUS_BADGES.fetch(pilot.status)}")
  end

  # The jobs table, showing only this pilot's jobs.
  def pilot_jobs_path(pilot, **)
    jobs_path(q: { pilot_id_eq: pilot.id }, **)
  end
end
