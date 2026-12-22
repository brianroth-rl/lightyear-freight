module PilotsHelper
  # Pilots for a dropdown, with what helps to choose between them.
  # Such as "Ric Olie: Light freight up to 250 metric tons, flying now, 2 scheduled".
  # Pilots who can't carry the weight can't be chosen, unless they already are.
  def pilot_choices(pilots, weight: nil, chosen: nil)
    flying = Job.in_transit.group(:pilot_id).count
    scheduled = Job.scheduled.group(:pilot_id).count
    pilots.order(:name).map do |pilot|
      waiting = scheduled[pilot.id]
      facts = [license_text(pilot), flying[pilot.id] ? "flying now" : "not flying", ("#{waiting} scheduled" if waiting)]
      too_heavy = weight && !pilot.can_carry?(weight) && pilot.id != chosen
      ["#{pilot.name}: #{facts.compact_blank.join(', ')}", pilot.id, { disabled: too_heavy.presence }.compact]
    end
  end

  # Such as "Light freight up to 250 metric tons"
  def license_text(pilot)
    return if pilot.licence.nil?

    "#{pilot.licence} #{pilot.weight_limit ? "up to #{pilot.weight_limit} metric tons" : 'of any weight'}"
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
