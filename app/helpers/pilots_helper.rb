module PilotsHelper
  # What helps to choose between pilots, a line at a time.
  def pilot_choice_facts(choice)
    spot = choice.spot
    return [license_text(choice.pilot), pilot_workload(choice)].compact if spot.nil?

    way = "Flies #{light_years(spot.empty)} light-years empty from #{spot.from}" if spot.empty.positive?
    way ||= "Already in #{spot.from} by then" if spot.from
    ["Pickup #{stardate(spot.pickup_at)}", way, license_text(choice.pilot)].compact
  end

  # Why a pilot can't take the job.
  def pilot_problem(choice)
    case choice.problem
    when :too_heavy then "License covers up to #{choice.pilot.weight_limit} metric tons"
    when :too_late then "Too late for the promised time"
    when :away then choice.pilot.status.humanize
    end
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

  # Such as "Flying now, 2 scheduled"
  def pilot_workload(choice)
    "#{choice.flying ? 'Flying now' : 'Not flying'}, #{choice.scheduled} scheduled"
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
