module Scoring
  # Turns booking score runs into text for the terminal.
  class BookingReport
    KINDS = { "guessed" => "Guessed", "missed" => "Missed", "wrong" => "Wrong value", "not_said" => "Not said", "made_up" => "Made up" }.freeze

    def self.line(result)
      "#{result['outcome'] == 'right' ? 'ok ' : 'XX '} #{result['name'].humanize.ljust(26)} #{result['outcome'].humanize}"
    end

    def self.history(runs)
      rows = runs.map do |run|
        [
          run.id.to_s.rjust(3), run.created_at.strftime("%Y-%m-%d %H:%M"), run.model.ljust(18), run.prompt_version,
          "#{run.count('right')}/#{run.marked_count}".rjust(6), *KINDS.keys.map { |kind| run.problem_count(kind).to_s.rjust(8) },
          run.refused_count.to_s.rjust(8), Report.dollars(run.cost_usd).rjust(6), ("incomplete" unless run.complete?)
        ].compact.join("  ")
      end
      ["Run  When (UTC)        Model               Prompt     Right   Guessed    Missed     Wrong  Not said   Made up   Refused    Cost", *rows].join("\n")
    end

    def initialize(run)
      @run = run
    end

    def to_s
      [summary, mistakes, refused].compact.join("\n\n")
    end

    private

    attr_reader :run

    def summary
      lines = ["Right            #{run.count('right')} of #{run.marked_count} bookings"]
      lines += KINDS.map { |kind, label| "#{label.ljust(16)} #{run.problem_count(kind)}" }
      lines << "Refused by Ruby  #{run.refused_count} values"
      lines << "Calls            #{run.results.sum { |result| result['calls'] }}"
      lines << "Cost             #{Report.dollars(run.cost_usd)}"
      lines << "Failed           #{run.count('failed')}, left out of the score" if run.count("failed").positive?
      lines << "Not finished     #{run.results.size} of #{run.planned_count} bookings" if run.results.size < run.planned_count
      lines.join("\n")
    end

    def mistakes
      wrong = run.results.reject { |result| result["outcome"] == "right" }
      ["What went wrong", *wrong.map { |result| mistake(result) }].join("\n") if wrong.any?
    end

    def mistake(result)
      lines = ["  #{result['name'].humanize}"]
      lines << "    Error:    #{result['error']}" if result["error"]
      lines += result["problems"].map { |problem| "    #{describe(problem)}" }
      lines << "    Claude:   #{result['reply'].squish}" if result["reply"].present?
      lines.join("\n")
    end

    def describe(problem)
      about, expected, found = problem.values_at("about", "expected", "found")
      case problem["kind"]
      when "guessed" then "Guessed:  #{about}, #{found}"
      when "missed" then "Missed:   #{about}, #{expected}"
      when "wrong" then "Wrong:    #{about}, #{found} instead of #{expected}"
      when "made_up" then "Made up:  #{found}"
      else "Not said: nothing in the reply matches #{expected}"
      end
    end

    # Not mistakes in the booking, because Ruby stopped them.
    def refused
      rows = run.results.flat_map do |result|
        result["refused"].map { |value| "  #{result['name'].humanize}: #{value['field']} #{value['value'].inspect}. #{value['reason']}" }
      end
      ["Refused by Ruby", *rows].join("\n") if rows.any?
    end
  end
end
