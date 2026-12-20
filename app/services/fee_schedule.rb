# The fee rules. Claude reads them from `rules` and Ruby does the arithmetic in `price`,
# so both always work from the same numbers.
class FeeSchedule
  Price = Data.define(:amount, :calculation)

  DOCKING_FREE_HOURS = 2
  DOCKING_RATE = 150
  REDELIVERY_FEE = 400
  SPECIAL_HANDLING_FEE = 250
  STORAGE_FREE_DAYS = 1
  STORAGE_RATE = 75

  CHARGE_TYPES = %w[docking_wait redelivery special_handling storage].freeze

  class << self
    def rules
      {
        "docking_wait" => "The first #{DOCKING_FREE_HOURS} hours are free, then #{DOCKING_RATE} credits per hour, rounded up to a full hour.",
        "redelivery" => "#{REDELIVERY_FEE} credits when the recipient is absent or refuses a correct delivery.",
        "special_handling" => "#{SPECIAL_HANDLING_FEE} credits when cargo needs unplanned containment, feeding or calming.",
        "storage" => "#{STORAGE_RATE} credits per day after the first day, when the customer asks us to hold cargo."
      }
    end

    # quantity is the total hours or days, before the free allowance comes off.
    def price(charge_type, quantity)
      case charge_type
      when "docking_wait" then timed(quantity, DOCKING_FREE_HOURS, DOCKING_RATE, "hour")
      when "storage" then timed(quantity, STORAGE_FREE_DAYS, STORAGE_RATE, "day")
      when "redelivery" then Price.new(amount: REDELIVERY_FEE, calculation: "Flat fee")
      when "special_handling" then Price.new(amount: SPECIAL_HANDLING_FEE, calculation: "Flat fee")
      else raise ArgumentError, "unknown charge type: #{charge_type}"
      end
    end

    private

    def timed(quantity, free, rate, unit)
      billable = [(quantity - free).ceil, 0].max
      total = quantity.to_f.round(2).to_s.delete_suffix(".0")
      Price.new(amount: billable * rate, calculation: "#{total} #{unit}s, less #{free} free, is #{billable} × #{rate} cr")
    end
  end
end
