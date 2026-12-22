module Seeds
  # Adds the suggested amounts in system_charges.yml. Jobs that are already booked aren't affected.
  module SystemCharges
    FILE = Rails.root.join("db/seeds/system_charges.yml")

    # Returns how many were added. Leaves out any kind of charge that a system has already been given.
    def self.add
      SystemCharge.transaction do
        YAML.load_file(FILE).sum do |system, amounts|
          destination = Destination.find_by!(name: system)
          missing = amounts.except(*destination.system_charges.distinct.pluck(:kind))
          missing.each { |kind, amount| destination.system_charges.create!(kind:, amount:, starts_on: Date.current) }.size
        end
      end
    end
  end
end
