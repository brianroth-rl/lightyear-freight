class LabelNotesJob < ApplicationJob
  queue_as :default
  # Every attempt costs money. Clicking again carries on with the jobs that are left.
  sidekiq_options retry: false

  def perform(run_id)
    run = LabelRun.find(run_id)
    return unless run.queued?

    run.running!
    label(run)
    run.update!(status: run.error ? :failed : :finished)
  rescue StandardError => e
    run&.update!(status: :failed, error: e.message.truncate(255))
    raise
  end

  private

  # Never more jobs than the manager was shown a price for.
  def label(run)
    Labelling::LabelJobs.new(model: run.model).call(JobLabel.jobs_to_label.first(run.planned_count)) do |job, reply|
      run.cost_usd += reply.cost_usd.to_f
      if reply.error
        run.failed_count += 1
        run.error = "#{job.reference}: #{reply.error}".truncate(255)
      else
        run.labelled_count += 1
      end
      run.save!
    end
  end
end
