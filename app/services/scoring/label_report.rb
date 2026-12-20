module Scoring
  # Turns label score runs into text for the terminal.
  class LabelReport
    MISTAKES = %w[missed invented wrong_cause wrong_quantity].freeze

    def self.history(runs)
      rows = runs.map do |run|
        [
          run.id.to_s.rjust(3), run.created_at.strftime("%Y-%m-%d %H:%M"), run.model.ljust(18), run.prompt_version,
          "#{run.count('right')}/#{run.marked_count}".rjust(8), *MISTAKES.map { |mistake| run.count(mistake).to_s.rjust(8) },
          Report.dollars(run.cost_usd).rjust(6), ("incomplete" unless run.complete?)
        ].compact.join("  ")
      end
      ["Run  When (UTC)        Model               Prompt       Right    Missed  Invented     Cause  Quantity    Cost", *rows].join("\n")
    end

    def initialize(run)
      @run = run
    end

    def to_s
      [summary, causes, mistakes].compact.join("\n\n")
    end

    private

    attr_reader :run

    def summary
      lines = [
        "Right            #{run.count('right')} of #{run.marked_count} jobs",
        "Missed           #{run.count('missed')}",
        "Invented         #{run.count('invented')}",
        "Wrong cause      #{run.count('wrong_cause')}",
        "Wrong quantity   #{run.count('wrong_quantity')}",
        "Rejected         #{run.results.sum { |result| result['rejected'] }} events, by Ruby's checks",
        "Cost             #{Report.dollars(run.cost_usd)}"
      ]
      lines << "Failed calls     #{run.count('failed')}, left out of the score" if run.count("failed").positive?
      lines << "Not finished     #{run.results.size} of #{run.planned_count} jobs" if run.results.size < run.planned_count
      lines.join("\n")
    end

    # Of the events Claude found, how often it blamed the right party.
    def causes
      found = run.results.filter_map do |result|
        event = result["found"].find { |candidate| candidate["what"] == result.dig("truth", "event") }
        [result["truth"]["cause"], event["cause"]] if event
      end
      rows = found.group_by(&:first).map do |cause, pairs|
        "  #{cause.humanize.ljust(12)} #{pairs.count { |truth, answer| truth == answer }} of #{pairs.size} right"
      end
      ["Who caused it", *rows].join("\n") if rows.any?
    end

    def mistakes
      wrong = run.results.reject { |result| result["outcome"] == "right" }
      ["What went wrong", *wrong.map { |result| mistake(result) }].join("\n") if wrong.any?
    end

    def mistake(result)
      lines = ["  #{result['reference']}: #{result['outcome'].humanize(capitalize: false)}"]
      return (lines << "    Error:    #{result['error']}").join("\n") if result["error"]

      truth = result["truth"]
      lines << "    Expected: #{truth ? describe(truth['event'], truth) : 'nothing'}"
      lines << "    Found:    nothing" if result["found"].empty?
      result["found"].each { |event| lines << "    Found:    #{describe(event['what'], event)}: #{event['quote']}" }
      lines.join("\n")
    end

    def describe(what, event)
      [what.humanize(capitalize: false), event["cause"], event["quantity"]].compact.join(", ")
    end
  end
end
