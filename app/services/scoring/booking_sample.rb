module Scoring
  # One sample booking request and its answer, from db/seeds/booking_requests.yml.
  class BookingSample
    FILE = Rails.root.join("db/seeds/booking_requests.yml")
    DATE = "%-d %B %Y".freeze

    attr_reader :name, :set_by_hand, :mentions

    def self.all
      YAML.load_file(FILE).map { |entry| new(entry) }
    end

    def initialize(entry)
      @name = entry.fetch("name")
      @entry = entry
      @set_by_hand = entry.fetch("set_by_hand", {})
      @mentions = entry.fetch("mentions", [])
      @today = Date.current
    end

    def messages
      dates = { weekday: (@today + 4).strftime("%A"), date: (@today + 8).strftime(DATE), past_date: (@today - 7).strftime(DATE) }
      @entry.fetch("messages").map { |message| format(message, dates).strip }
    end

    # Booking field => the right value. :any means anything but blank.
    def expected
      key = @entry.fetch("expected")
      {
        "customer_id" => key["customer"] && Customer.find_by!(name: key["customer"]).id, "cargo" => key["cargo"],
        "mass_tonnes" => key["weight"], "origin" => key["origin"], "destination" => key["destination"],
        "promised_at" => key["days"] && Time.zone.parse("#{@today + key['days']} #{key.fetch('time', '17:00')}"),
        "pilot_id" => pilot(key["pilot"]), "quoted_price" => key["price"] || suggested_price(key)
      }
    end

    # The customers, pilots and systems it needs that aren't in the database.
    def missing
      key = @entry.fetch("expected")
      [
        (key["customer"] if key["customer"] && !Customer.exists?(name: key["customer"])),
        (key["pilot"] if key["pilot"] && key["pilot"] != "any" && !Pilot.active.exists?(name: key["pilot"])),
        *(key.values_at("origin", "destination").compact - Job.systems)
      ].compact
    end

    private

    # With the distance, if the request gives both ends.
    def suggested_price(key)
      return if key["weight"].nil?

      ends = key.values_at("origin", "destination").compact
      distance = StarMap.new.route(*ends)&.distance if ends.size == 2
      SuggestedPrice.for(key["weight"], distance:)&.amount
    end

    def pilot(name)
      return :any if name == "any"

      name && Pilot.find_by!(name:).id
    end
  end
end
