# Every destination and lane, and the shortest way between any two places. It reads the database once,
# so make a new one for each request.
class StarMap
  # The map has no scale of its own. We say the galaxy, 1,480 pixels wide on it, is 100,000 light-years across.
  LIGHT_YEARS_PER_PIXEL = 100_000 / 1_480.0

  # From pickup to delivery: 2 days for loading and unloading, and the flight on top. Every ship flies at the same speed.
  FIXED_HOURS = 48
  LIGHT_YEARS_PER_DAY = 25_000

  # Such as "3.6 days"
  def self.days(hours)
    number = format("%.1f", hours / 24.0).delete_suffix(".0")
    "#{number} days"
  end

  # How long a ship takes to fly there empty, without any loading.
  def self.flight_time(light_years)
    (light_years * 24.0 * 60 / LIGHT_YEARS_PER_DAY).ceil.minutes
  end

  Route = Data.define(:stops, :distance) do
    def travel_hours
      (FIXED_HOURS + (distance * 24.0 / LIGHT_YEARS_PER_DAY)).round
    end

    # The places on the way, without the two ends.
    def between
      stops[1..-2]
    end
  end

  def destinations
    @destinations ||= Destination.order(:name).to_a
  end

  # Pairs of destinations.
  def lanes
    @lanes ||= begin
      by_id = destinations.index_by(&:id)
      Lane.order(:id).pluck(:from_id, :to_id).map { |ids| by_id.fetch_values(*ids) }
    end
  end

  # The shortest route by lane, or nil if there isn't one.
  def route(from, to)
    distance = distances(from)[to]
    return if distance.nil?

    stops = [to]
    stops.unshift(previous_stops(from)[stops.first]) until stops.first == from
    Route.new(stops:, distance: distance.round)
  end

  # Where a ship is on the map once it has flown this share of its route, as [x, y, the way it is heading in degrees].
  def position(stops, share)
    places = destinations.index_by(&:name).values_at(*stops)
    return if places.size < 2 || places.any?(&:nil?)

    legs = places.each_cons(2).map { |one, other| [one, other, Math.hypot(other.map_x - one.map_x, other.map_y - one.map_y)] }
    left = legs.sum(&:last) * share.clamp(0, 1)
    one, other, length = legs.find { |leg| (left -= leg.last) <= 0 } || legs.last
    done = 1 + (left.clamp(-length, 0) / length)
    across = other.map_x - one.map_x
    down = other.map_y - one.map_y
    [(one.map_x + (across * done)).round, (one.map_y + (down * done)).round, (Math.atan2(down, across) * 180 / Math::PI).round]
  end

  # Routes to the closest places, nearest first.
  def nearest(name, count = 5)
    distances(name).except(name).min_by(count, &:last).map { |place, _| route(name, place) }
  end

  private

  def distances(from)
    explore(from).first
  end

  def previous_stops(from)
    explore(from).last
  end

  # Dijkstra's algorithm. It always moves on from the closest place it hasn't finished with, so the first
  # time it finishes with a place, it has found the shortest way there. Returns each place's distance, and
  # the stop before it.
  def explore(from)
    @explored ||= {}
    @explored[from] ||= begin
      best = neighbors.key?(from) ? { from => 0 } : {}
      previous = {}
      finished = {}
      while (place, so_far = best.except(*finished.keys).min_by(&:last))
        finished[place] = so_far
        neighbors[place].each do |neighbor, length|
          next if best[neighbor] && best[neighbor] <= so_far + length

          best[neighbor] = so_far + length
          previous[neighbor] = place
        end
      end
      [finished, previous]
    end
  end

  # Each place's name => the places one lane away, with the length of that lane.
  def neighbors
    @neighbors ||= destinations.to_h { |destination| [destination.name, {}] }.tap do |all|
      lanes.each do |one, other|
        length = Math.hypot(one.map_x - other.map_x, one.map_y - other.map_y) * LIGHT_YEARS_PER_PIXEL
        all[one.name][other.name] = all[other.name][one.name] = length
      end
    end
  end
end
