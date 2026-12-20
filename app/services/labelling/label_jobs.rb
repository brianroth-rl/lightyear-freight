module Labelling
  # Labels jobs and saves each one as it comes in. Stopping is safe: running it again carries on
  # with the jobs that are left.
  class LabelJobs
    def initialize(model: Rails.configuration.x.claude.label_model)
      @model = model
    end

    def call(jobs = JobLabel.jobs_to_label)
      AskAll.new(model: @model).call(jobs) do |job, reply|
        save(job, reply) if reply.error.nil?
        yield job, reply if block_given?
      end
    end

    private

    def save(job, reply)
      label = JobLabel.find_or_initialize_by(job_id: job.id)
      label.update!(
        model: @model, prompt_version: Prompt.version, notes_digest: JobLabel.digest(job), events: reply.events,
        response: reply.result.response, cost_usd: reply.cost_usd,
        input_tokens: reply.result.input_tokens, output_tokens: reply.result.output_tokens
      )
    end
  end
end
