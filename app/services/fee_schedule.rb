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

  # Money we paid out for the job. The customer is billed exactly what we paid.
  AT_COST = %w[bribe docking_fee other_fee].freeze
  CHARGE_TYPES = (%w[docking_wait redelivery special_handling storage] + AT_COST).freeze

  # Docks charge a fee of their own, which is one of the system charges. Ours is for anything they cost on top of it.
  LABELS = { "docking_fee" => "Extra docking fee", "system_docking_fee" => "Docking fee" }.freeze

  class << self
    # What a type of charge is called on the pages.
    def label(charge_type)
      LABELS.fetch(charge_type.to_s) { charge_type.to_s.humanize }
    end

    def rules
      {
        "docking_wait" => "The first #{DOCKING_FREE_HOURS} hours are free, then #{DOCKING_RATE} credits per hour, rounded up to a full hour.",
        "redelivery" => "#{REDELIVERY_FEE} credits when the recipient is absent or refuses a correct delivery.",
        "special_handling" => "#{SPECIAL_HANDLING_FEE} credits when cargo needs unplanned containment, cooling or making safe.",
        "storage" => "#{STORAGE_RATE} credits per day after the first day, when the customer asks us to hold cargo.",
        "bribe" => "The exact credits we had to pay someone to let the job go ahead.",
        "docking_fee" => "The exact credits a station or port charged us for a dock, on top of the system's own docking fee. Time spent waiting for a dock is docking_wait instead.",
        "other_fee" => "The exact credits of any other fee we had to pay to do the job, such as a toll or a permit."
      }
    end

    # quantity is the total hours or days, before the free allowance comes off, or the credits we paid.
    def price(charge_type, quantity)
      case charge_type
      when "docking_wait" then timed(quantity, DOCKING_FREE_HOURS, DOCKING_RATE, "hour")
      when "storage" then timed(quantity, STORAGE_FREE_DAYS, STORAGE_RATE, "day")
      when "redelivery" then Price.new(amount: REDELIVERY_FEE, calculation: "Flat fee")
      when "special_handling" then Price.new(amount: SPECIAL_HANDLING_FEE, calculation: "Flat fee")
      when *AT_COST then Price.new(amount: quantity.ceil, calculation: "Billed at cost")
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
