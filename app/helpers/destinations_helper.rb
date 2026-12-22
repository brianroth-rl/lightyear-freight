module DestinationsHelper
  # A system's name, linked to its page if it has one.
  def destination_link(name)
    # Rails remembers the answer for the rest of the request, so a whole table needs one query.
    return name unless Destination.pluck(:name).include?(name)

    link_to name, destination_path(name.parameterize), class: "link link-hover"
  end

  def route_with_link(job)
    safe_join([job.origin, " → ", destination_link(job.destination)])
  end

  # Shared by everything on the page, so a whole table reads the map once.
  def star_map
    @star_map ||= StarMap.new
  end

  # To the nearest 100, which is as close as the map can say.
  def light_years(distance)
    number_with_delimiter(distance.round(-2))
  end

  def stops_with_links(stops)
    safe_join(stops.map { |name| destination_link(name) }, " → ")
  end

  # Such as "41,000 light-years, by way of Scarif and Nal Hutta"
  def route_summary(route)
    way = route.between.any? ? ", by way of #{route.between.to_sentence}" : ", direct"
    "#{light_years(route.distance)} light-years#{way}"
  end

  # On the star map, these names go to the left of their planets to keep clear of others.
  NAMES_ON_THE_LEFT = %w[Nevarro Mustafar Utapau Ryloth Kamino Christophsis Corellia Mandalore].freeze

  # These would have a lane running through them, so they go a little lower or higher.
  NAME_MOVES = { "Jedha" => 1.2, "Scarif" => 1.2, "Kessel" => -0.7 }.freeze

  # Where a place's name goes, as [x, y, text-anchor].
  def star_map_label(place, gap, left: NAMES_ON_THE_LEFT.include?(place.name))
    down = 0.4 + NAME_MOVES.fetch(place.name, 0)
    [place.map_x + (left ? -gap : gap), place.map_y + (gap * down), left ? "end" : "start"]
  end

  # Each job being flown, with where its ship is on the map. A late one waits just short of where it's going.
  def ships_on_map
    Job.in_transit.includes(:pilot).order(:id).filter_map do |job|
      route = job.travel_route(star_map) or next
      share = (Time.current - job.picked_up_at) / (job.travel_hours || route.travel_hours).hours
      position = star_map.position(route.stops, share.clamp(0.03, 0.97))
      [job, *position] if position
    end
  end

  # Shown straight from the Star Wars wiki, like the pilots. We don't keep a copy.
  def destination_picture(place)
    image_tag place.picture_url,
              alt: "#{place.name} from space", width: 128, height: 128, referrerpolicy: "no-referrer",
              class: "size-28 shrink-0 rounded-full border-4 border-base-100 bg-black object-cover sm:size-32"
  end

  # Such as "2 suns, 3 moons". A number we don't know is left out.
  def sky_text(place)
    known = { "sun" => place.suns, "moon" => place.moons }.compact
    known.map { |name, count| count.zero? ? "no #{name}s" : pluralize(count, name) }.join(", ").upcase_first.presence
  end

  # Exegol's day lasts 53 of ours.
  def day_length_text(hours)
    return if hours.nil?

    hours < 100 ? pluralize(hours, "hour") : "#{(hours / 24.0).round} standard days"
  end

  # Such as a link to a customer, then "12 jobs".
  def most_common_text(found, &)
    return "None yet" if found.nil?

    key, count = found
    safe_join([capture(key, &), ", #{pluralize(count, 'job')}"])
  end
end
