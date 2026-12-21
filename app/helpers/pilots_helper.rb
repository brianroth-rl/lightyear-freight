module PilotsHelper
  # Pilots for a dropdown, with what helps to choose between them.
  # Such as "Ric Olie: Light freight, flying now, 2 scheduled".
  def pilot_choices(pilots)
    flying = Job.in_transit.group(:pilot_id).count
    scheduled = Job.scheduled.group(:pilot_id).count
    pilots.order(:name).map do |pilot|
      waiting = scheduled[pilot.id]
      facts = [pilot.licence, flying[pilot.id] ? "flying now" : "not flying", ("#{waiting} scheduled" if waiting)]
      ["#{pilot.name}: #{facts.compact_blank.join(', ')}", pilot.id]
    end
  end

  PILOT_STATUS_BADGES = { "active" => "badge-success", "on_leave" => "badge-info", "grounded" => "badge-error" }.freeze

  def pilot_status_badge(pilot)
    tag.span(pilot.status.humanize, class: "badge badge-soft whitespace-nowrap #{PILOT_STATUS_BADGES.fetch(pilot.status)}")
  end

  # The character's picture, shown straight from the Star Wars wiki. We don't keep a copy.
  def pilot_picture(pilot)
    return if pilot.picture_url.blank?

    image_tag pilot.picture_url,
              alt: "Profile picture of #{pilot.name}", width: 120, height: 120, referrerpolicy: "no-referrer",
              class: "size-30 rounded-box bg-base-300 object-cover object-top"
  end
end
