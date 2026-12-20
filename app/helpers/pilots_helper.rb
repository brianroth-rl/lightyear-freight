module PilotsHelper
  PILOT_STATUS_BADGES = { "active" => "badge-success", "on_leave" => "badge-info", "grounded" => "badge-error" }.freeze

  def pilot_status_badge(pilot)
    tag.span(pilot.status.humanize, class: "badge badge-soft whitespace-nowrap #{PILOT_STATUS_BADGES.fetch(pilot.status)}")
  end

  # A photo picked by a public website. It only gets the pilot's number, and picks the same photo every time.
  def pilot_picture(pilot)
    image_tag "https://picsum.photos/seed/pilot-#{pilot.id}/240/240",
              alt: "Profile picture of #{pilot.name}", width: 120, height: 120, referrerpolicy: "no-referrer",
              class: "size-30 shrink-0 rounded-box bg-base-300"
  end
end
