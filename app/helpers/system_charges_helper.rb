module SystemChargesHelper
  # Such as "3 credits per metric ton" for a tariff, and "80 credits" for a fee.
  def charge_amount(charge)
    amount = credits(SystemCharge.plain(charge.amount))
    charge.tariff? ? safe_join([amount, " per metric ton"]) : amount
  end

  # What a job's tariff was fixed at when it was booked.
  def job_tariff(job)
    return "None" if job.tariff_rate.nil?

    safe_join([credits(job.tariff_amount), " at ", credits(SystemCharge.plain(job.tariff_rate)), " per metric ton"])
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
