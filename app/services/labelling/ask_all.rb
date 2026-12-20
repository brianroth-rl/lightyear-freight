module Labelling
  # Asks Claude about many jobs, a few at a time. Yields each job with its Reply, in order.
  # Only the waiting happens in threads: the database is used on the calling thread alone.
  class AskAll
    AT_ONCE = 5
    # Stops a missing key or an empty balance from failing hundreds of times.
    MAX_FAILURES_IN_A_ROW = 3

    Reply = Data.define(:events, :result, :error) do
      def cost_usd
        result&.cost_usd
      end
    end

    def initialize(model:)
      @model = model
    end

    def call(jobs)
      failures = 0
      jobs.each_slice(AT_ONCE) do |slice|
        prompts = slice.map { |job| Prompt.new(job) }
        answers = prompts.map { |prompt| Thread.new { ask(prompt) } }.map(&:value)

        # Everything in the slice has been paid for, so all of it is used before stopping.
        slice.zip(answers).each do |job, (result, error)|
          failures = error ? failures + 1 : 0
          yield job, Reply.new(events: error ? [] : AnswerCheck.new(result.answer, job).call, result:, error:)
        end
        break if failures >= MAX_FAILURES_IN_A_ROW
      end
    end

    private

    # Returns the result and the error. An answer that was cut off has both, because it still cost money.
    def ask(prompt)
      result = nil
      ClaudeCall.new(prompt, model: @model, answer: Answer).call { |received| result = received }
      [result, nil]
    rescue ClaudeCall::Failed => e
      [result, e.message]
    end
  end
end
