# Who buys what, where it goes and who flies it. It reads the accounts, pilots and star map from the database,
# and only makes choices: nothing here is saved. The sample data and the simulation both use it.
#
# It remembers when each pilot is next free, because a pilot carries one job at a time. So ask for jobs in the
# order they were picked up.
class Trade
  Item = Data.define(:name, :seller, :weights, :permit)
  HANDOVER = 2.hours

  DATA_DIR = Rails.root.join("db/seeds")

  # With everything that the files in db/seeds say about who buys and carries what.
  def self.from_files(random: Random.new, star_map: StarMap.new)
    customers, sellers, items, pilots = %w[customers sellers items pilots].map { |name| YAML.load_file(DATA_DIR.join("#{name}.yml")) }
    new(random:, star_map:, items:, buyers: customers + sellers.select { |seller| seller.key?("buys") },
        permits: pilots.to_h { |pilot| [pilot.fetch("name"), pilot.fetch("permits", [])] })
  end

  # buyers are entries from customers.yml and sellers.yml, items is items.yml, and permits is each pilot's
  # name => the kinds of freight they may carry.
  def initialize(random:, buyers:, items:, permits:, star_map: StarMap.new)
    @random = random
    @permits = permits
    @accounts = Account.all.index_by(&:name)
    @pilots = Pilot.order(:id).to_a
    @items = items.flat_map { |type, weights| weights.map { |name, details| item(name, details.fetch("load"), type) } }.compact.index_by(&:name)
    @buyers = known(buyers).index_by { |buyer| buyer.fetch("name") }
    @star_map = star_map
    @free_from = Hash.new(Time.zone.at(0))
  end

  # Each job can have its own random numbers.
  attr_writer :random

  # Whether there is anybody to buy anything.
  def open?
    @buyers.any?
  end

  # A job's details, apart from the pilot, the dates and its number.
  def order(customer: nil, item: nil)
    customer = @accounts.fetch(customer || often(@buyers.keys) { |name, _| @buyers[name].fetch("orders") })
    # The first thing on the list is bought the most.
    item = @items.fetch(item || often(@buyers[customer.name].fetch("buys")) { |_, index| 5 - index })
    mass = random.rand(Range.new(*item.weights))
    route = @star_map.route(item.seller.home_system, customer.home_system)
    distance_price = SuggestedPrice.distance_part(route.distance)
    {
      customer_id: customer.id, seller_id: item.seller.id, cargo: item.name, mass_tonnes: mass,
      origin: item.seller.home_system, destination: customer.home_system,
      distance_light_years: route.distance, route_stops: route.stops, travel_hours: route.travel_hours, distance_price:,
      quoted_price: [(800 + (mass * 12) + random.rand(0..600) + distance_price) / 50 * 50, 50].max
    }
  end

  # Whether their license covers the weight, and they have the permit for that kind of freight.
  def may_carry?(pilot, order)
    permit = @items.fetch(order[:cargo]).permit
    pilot.can_carry?(order[:mass_tonnes]) && (permit.nil? || @permits.fetch(pilot.name, []).include?(permit))
  end

  # Somebody who can carry the job, whether or not they are free.
  def pilot_for(order)
    able(order).sample(random:)
  end

  # Somebody who can carry the job and is free by then, or nil.
  def free_pilot_for(order, at)
    able(order).select { |pilot| @free_from[pilot] <= at }.sample(random:)
  end

  # Who picks the job up, and when, which is later than asked if everybody who could take it is flying.
  def pick_up(order, at)
    pilot = free_pilot_for(order, at)
    return [pilot, at] if pilot

    pilot = able(order).min_by { |candidate| @free_from[candidate] }
    [pilot, @free_from[pilot] + HANDOVER]
  end

  def busy_until(pilot, time)
    @free_from[pilot] = time
  end

  private

  attr_reader :random

  def item(name, weights, type)
    @sellers ||= ::Item.includes(:account).to_h { |listed| [listed.name, listed.account] }
    Item.new(name:, seller: @sellers[name], weights:, permit: (type unless type == "general")) if @sellers.key?(name)
  end

  def able(order)
    @pilots.select { |pilot| may_carry?(pilot, order) }
  end

  # Without the accounts and items that aren't in the database.
  def known(buyers)
    here = buyers.select { |buyer| @accounts.key?(buyer.fetch("name")) }
    here.map { |buyer| buyer.merge("buys" => buyer.fetch("buys") & @items.keys) }.reject { |buyer| buyer["buys"].empty? }
  end

  # Picks one of the list, where the block says how often each comes up compared with the others.
  def often(list, &)
    shares = list.each_with_index.map(&)
    left = random.rand(shares.sum)
    list[shares.index { |share| (left -= share).negative? }]
  end
end
