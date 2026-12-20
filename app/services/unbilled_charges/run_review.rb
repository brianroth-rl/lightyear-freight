module UnbilledCharges
  # Runs one review from start to finish: ask Claude, check the answer, record the issues.
  class RunReview
    def initialize(review)
      @review = review
      @job = review.job
    end

    def call
      prompt = Prompt.new(job)
      claude = ClaudeCall.new(prompt, model: review.model, answer: Answer)
      review.update!(status: :running, prompt_version: Prompt.version, request: claude.request_as_sent)

      checked = AnswerCheck.new(ask(claude).answer, job).call
      ActiveRecord::Base.transaction do
        checked.select(&:ok?).each { |finding| record_issue(finding) }
        review.update!(status: :succeeded, findings: checked.map(&:to_h))
      end
    rescue ClaudeCall::Failed => e
      review.fail_with!(e.message)
    rescue StandardError
      review.fail_with!("Something went wrong in our own code. The Sidekiq log has the details.")
      raise
    end

    private

    attr_reader :review, :job

    def ask(claude)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      claude.call do |result|
        review.update!(
          response: result.response, cost_usd: result.cost_usd,
          input_tokens: result.input_tokens, output_tokens: result.output_tokens
        )
      end
    ensure
      review.update!(duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round)
    end

    # One issue per charge type per job, so reviewing again never repeats one. A decision the
    # manager has already made is left alone.
    def record_issue(finding)
      issue = job.issues.unbilled_charge.find_or_initialize_by(charge_type: finding.charge_type)
      return if issue.accepted? || issue.dismissed?

      issue.update!(
        review:, status: :open, amount: finding.amount, calculation: finding.calculation,
        explanation: finding.explanation, evidence: "“#{finding.quote.squish}”",
        arose_at: job.notes.find(finding.note_id).recorded_at
      )
    end
  end
end
