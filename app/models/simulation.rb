# The switch for the simulation, and what its last run did. There is only ever one, and it starts switched off.
#
# While it is on, the time the app wasn't running is caught up on. The time it was switched off isn't.
class Simulation < ApplicationRecord
  # It runs every hour, so by now at least one run has been missed.
  OVERDUE_AFTER = 2.hours
  LOCK_WAIT_SECONDS = 10

  def self.current
    find_by(id: 1) || create_or_find_by!(id: 1)
  end

  def switch_on
    with_lock do
      now = Time.current
      update!(enabled: true, switched_on_at: now, simulated_through: now, pickups: 0, deliveries: 0, payments: 0, new_jobs: 0, problem: nil) unless enabled?
    end
  end

  def switch_off
    update!(enabled: false)
  end

  # Makes everything happen that should have by now. Returns false if it is switched off. If it is interrupted, the
  # next run carries on from where it got to.
  def run
    one_at_a_time do
      reload
      next false unless enabled?

      now = Time.current
      result = Simulator.new(from: simulated_through, to: now, switched_on_at:).call
      update!(simulated_through: now, **result)
      true
    end
  end

  def run_yet?
    simulated_through.present? && simulated_through > switched_on_at
  end

  def overdue?
    enabled? && simulated_through < OVERDUE_AFTER.ago
  end

  private

  def one_at_a_time
    connection = self.class.connection
    lock = "simulation_#{connection.current_database}"
    raise "The simulation is already running" unless connection.get_advisory_lock(lock, LOCK_WAIT_SECONDS)

    begin
      yield
    ensure
      connection.release_advisory_lock(lock)
    end
  end
end
