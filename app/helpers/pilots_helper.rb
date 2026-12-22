module PilotsHelper
  # Pilots for a dropdown, with what helps to choose between them.
  # Such as "Ric Olie: Light freight up to 250 metric tons, flying now, 2 scheduled".
  # Pilots who can't carry the weight can't be chosen, unless they already are.
  #
  # The block says where the job would fit in a pilot's plan, which adds when they could deliver it. `in_time` then says
  # whether that is soon enough to be chosen.
  def pilot_choices(pilots, weight: nil, chosen: nil, in_time: nil)
    flying = Job.in_transit.group(:pilot_id).count
    scheduled = Job.scheduled.group(:pilot_id).count
    pilots.order(:name).map do |pilot|
      waiting = scheduled[pilot.id]
      spot = yield(pilot) if block_given?
      facts = [(delivery_text(spot) if spot), license_text(pilot), flying[pilot.id] ? "flying now" : "not flying", ("#{waiting} scheduled" if waiting)]
      too_heavy = weight && !pilot.can_carry?(weight) && pilot.id != chosen
      too_late = spot && in_time && !in_time.call(spot)
      ["#{pilot.name}: #{facts.compact_blank.join(', ')}", pilot.id, { disabled: (too_heavy || too_late).presence }.compact]
    end
  end

  # Such as "could deliver 28 Dec 2026, 14:00, coming from Endor"
  def delivery_text(spot)
    "could deliver #{stardate(spot.done_at)}#{", coming from #{spot.from}" if spot.from}"
  end

  # Such as "At Endor since 20 Dec 2026, 14:00." or "Flying LF-1158 to Endor, expected 26 Dec 2026, 12:00."
  def pilot_whereabouts(plan)
    return "Hasn't flown for us yet." if plan.place.nil?

    place = system_link(plan.place)
    return safe_join(["At ", place, " since #{stardate(plan.there_at)}."]) if plan.carrying.nil?

    safe_join(["Flying ", link_to(plan.carrying.reference, job_path(plan.carrying), class: "link"), " to ", place, ", expected #{stardate(plan.there_at)}."])
  end

  # Such as "56,100 light-years from Naboo", for a planned stop.
  def empty_flight(stop)
    return "None" if stop.empty.zero?

    safe_join(["#{light_years(stop.empty)} light-years from ", system_link(stop.from)])
  end

  def system_link(name)
    stops_with_links([name])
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
