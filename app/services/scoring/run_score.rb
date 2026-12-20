require Rails.root.join("db/seeds/generator")

module Scoring
  # Asks Claude to review every marked job and marks the answers. Nothing here creates a
  # review or an issue, so the home page doesn't change.
  class RunScore
    # Stops a missing key or an empty balance from failing 35 times over.
    MAX_FAILURES_IN_A_ROW = 3

    class NotReady < StandardError; end

    def self.scenarios
      Seeds::Generator.scenarios
    end

    # Jobs whose notes are no longer the ones the answer key was written for.
    def self.changed_jobs
      counts = Note.written.joins(:job).group("jobs.reference").count
      scenarios.filter_map { |s| s["reference"] if counts[s["reference"]] != s["notes"].size }
    end

    def initialize(model:)
      @model = model
    end

    # Yields each result as it comes in. Saves after every call, so stopping halfway keeps
    # whatever has already been paid for.
    def call
      jobs = load_jobs
      run = ScoreRun.create!(
        model: @model, prompt_version: UnbilledCharges::Prompt.version,
        instructions: UnbilledCharges::Prompt.instructions, planned_count: jobs.size
      )

      jobs.each do |scenario, job|
        result = review(scenario, job)
        run.add(result)
        yield result if block_given?
        break if run.results.last(MAX_FAILURES_IN_A_ROW).count { |r| r["outcome"] == "failed" } == MAX_FAILURES_IN_A_ROW
      end
      run
    end

    private

    def load_jobs
      jobs = Job.where(reference: self.class.scenarios.pluck("reference")).index_by(&:reference)
      self.class.scenarios.map do |scenario|
        job = jobs[scenario["reference"]]
        raise NotReady, "#{scenario['reference']} isn't in the database. Run rake db:reset first." if job.nil?

        [scenario, job]
      end
    end

    def review(scenario, job)
      marker = Marker.new(scenario)
      base = { "reference" => job.reference, "group" => marker.group, "expected" => scenario["expected"], "rejected" => 0 }
      cost = nil
      claude = ClaudeCall.new(UnbilledCharges::Prompt.new(job), model: @model, answer: UnbilledCharges::Answer)
      answer = claude.call { |response| cost = response.cost_usd }.answer
      passed, rejected = UnbilledCharges::AnswerCheck.new(answer, job).call.partition(&:ok?)

      base.merge(marker.mark(passed), "rejected" => rejected.size, "cost_usd" => cost)
    rescue ClaudeCall::Failed => e
      base.merge("outcome" => "failed", "found" => [], "extra" => [], "cost_usd" => cost, "error" => e.message)
    end
  end
end
