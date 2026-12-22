namespace :jobs do
  desc "Plan the scheduled jobs that came with the sample data again, so their pilots can reach them. Changes only those."
  task plan_again: :environment do
    require Rails.root.join("db/seeds/generator")

    planned, moved, later = Job.transaction do
      # Jobs that were booked by hand keep their pilot and promised time.
      jobs = Job.scheduled.where.missing(:booking).where(planned_pickup_at: nil).where.not(travel_hours: nil).to_a
      by_hand = Job.scheduled.where(planned_pickup_at: nil).where.not(id: jobs.map(&:id))
      by_hand.each { |job| job.update!(pilot_assigned_at: job.created_at) }
      by_hand.includes(:pilot).map(&:pilot).uniq.each do |pilot|
        PilotPlan.new(pilot, except: jobs).stops.each { |stop| stop.job.update!(planned_pickup_at: stop.pickup_at) }
      end
      [jobs.size, *Seeds::Scheduling.new(permits: Seeds::Generator.permits, items: Seeds::Generator.items).call(jobs)]
    end
    puts "Planned #{planned} jobs again: #{moved} have another pilot, and #{later} a later promised time."
  end
end
