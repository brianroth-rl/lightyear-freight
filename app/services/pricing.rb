# Finds customers and destinations that cost us more than their price covers. No AI: it only uses
# the labels Claude has already made. The rules are in docs/PRICING_SPEC.md.
module Pricing
  # Invented rates, in credits and hours. Change them here.
  WAITING_RATE = 100
  NORMAL_UNLOADING_HOURS = 1
  LATE_PAYMENT_RATE = 0.01
  LATE_PAYMENT_DAYS = 30

  # Who gets flagged.
  MINIMUM_JOBS = 10
  MINIMUM_EXCESS_PERCENT = 5
  MINIMUM_COSTLY_JOBS = 4
  # With fewer jobs than this by others to a destination, a typical job to anywhere is used.
  MINIMUM_PEERS = 5
end
