module SystemChargesHelper
  # Such as "3 credits per metric ton" for a tariff, and "80 credits" for a fee.
  def charge_amount(charge)
    amount = credits(SystemCharge.plain(charge.amount))
    charge.tariff? ? safe_join([amount, " per metric ton"]) : amount
  end

  # What was fixed when a job was booked, as names and amounts. Those that don't apply are nil.
  def job_system_charges(job)
    transit = job.transit_fees.to_a
    [
      ["Tariff", job.tariff_rate && safe_join([credits(job.tariff_amount), " at ", credits(SystemCharge.plain(job.tariff_rate)), " per metric ton"])],
      ["Docking fee", job.docking_fee && credits(job.docking_fee)],
      ["Transit fees", (safe_join([credits(transit.sum(&:last)), ": ", transit_text(transit)]) if transit.any?)],
      ["Price with charges", (credits(job.total_price) if job.system_charges_total.positive?)]
    ]
  end

  # Such as "Scarif 40, Tatooine 25"
  def transit_text(fees)
    fees.map { |system, amount| "#{system} #{number_with_delimiter(amount)}" }.join(", ")
  end

  # Such as "The docking fee at Naboo changes to 90 credits on 3 Jan 2027."
  def charge_change(change)
    what = "The #{change.kind.humanize(capitalize: false)} at #{change.system}"
    day = short_date(change.starts_on)
    return "#{what} ends on #{day}." if change.amount.zero?

    amount = credits(SystemCharge.plain(change.amount))
    safe_join([what, " changes to ", amount, (" per metric ton" if change.kind == "tariff"), " on #{day}."])
  end

  # Only the amount, for places that say what it is.
  def current_charge(destination, kind)
    charge = destination.charge_on(kind, Date.current)
    charge&.amount&.positive? ? credits(SystemCharge.plain(charge.amount)) : "None"
  end

  # Kind by kind, newest first, each with the day it ends and whether it is coming, current or past.
  def charge_history(destination)
    saved = destination.system_charges.select(&:persisted?).group_by(&:kind)
    SystemCharge.kinds.keys.flat_map do |kind|
      charges = saved.fetch(kind, []).sort_by(&:starts_on)
      current = destination.charge_on(kind, Date.current)
      rows = charges.each_with_index.map do |charge, index|
        [charge, charges[index + 1]&.starts_on&.yesterday, charge_state(charge, current)]
      end
      rows.reverse
    end
  end

  private

  def charge_state(charge, current)
    return "Coming" if charge.starts_on.future?

    charge == current ? "Current" : "Past"
  end
end
