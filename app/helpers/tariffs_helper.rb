module TariffsHelper
  # Up to 2 decimal places, such as 7.25%.
  def tariff_rate(tariff)
    "#{number_with_precision(tariff.rate, precision: 2, strip_insignificant_zeros: true)}%"
  end

  def current_tariff(destination)
    tariff = destination.tariff_on(Date.current)
    tariff&.rate&.positive? ? tariff_rate(tariff) : "None"
  end

  # Newest first, each with the day it ends and whether it is coming, current or past.
  def tariff_history(destination)
    tariffs = destination.tariffs.select(&:persisted?).sort_by(&:starts_on)
    current = destination.tariff_on(Date.current)
    rows = tariffs.each_with_index.map do |tariff, index|
      ends_on = tariffs[index + 1]&.starts_on&.yesterday
      state = if tariff.starts_on.future? then "Coming"
              else tariff == current ? "Current" : "Past"
              end
      [tariff, ends_on, state]
    end
    rows.reverse
  end
end
