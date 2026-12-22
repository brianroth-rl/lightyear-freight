module Seeds
  # Who buys what, where it goes and who flies it. It reads the accounts, pilots and star map from the database,
  # and only makes choices: nothing here is saved.
  #
  # It remembers when each pilot is next free, because a pilot carries one job at a time. So ask for jobs in the
  # order they were picked up.
  class Trade
    Item = Data.define(:name, :seller, :weights, :permit)
    HANDOVER = 2.hours

    # buyers are entries from customers.yml and sellers.yml, items is items.yml, and permits is each pilot's
    # name => the kinds of freight they may carry.
    def initialize(random:, buyers:, items:, permits:)
      @random = random
      @buyers = buyers.index_by { |buyer| buyer.fetch("name") }
      @permits = permits
      @accounts = Account.all.index_by(&:name)
      @pilots = Pilot.order(:id).to_a
      @items = items.flat_map { |type, weights| weights.map { |name, details| item(name, details.fetch("load"), type) } }.index_by(&:name)
      @star_map = StarMap.new
      @free_from = Hash.new(Time.zone.at(0))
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
      Item.new(name:, seller: @sellers.fetch(name), weights:, permit: (type unless type == "general"))
    end

    def able(order)
      permit = @items.fetch(order[:cargo]).permit
      @pilots.select do |pilot|
        pilot.can_carry?(order[:mass_tonnes]) && (permit.nil? || @permits.fetch(pilot.name, []).include?(permit))
      end
    end

    # Picks one of the list, where the block says how often each comes up compared with the others.
    def often(list, &)
      shares = list.each_with_index.map(&)
      left = random.rand(shares.sum)
      list[shares.index { |share| (left -= share).negative? }]
    end
  end
end
