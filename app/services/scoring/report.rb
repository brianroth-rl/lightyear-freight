module Scoring
  # Turns score runs into text for the terminal.
  class Report
    GOOD = %w[caught avoided].freeze

    def self.line(result)
      mark = GOOD.include?(result["outcome"]) && result["extra"].empty? ? "ok " : "XX "
      "#{mark} #{result['reference']}  #{result['group'].humanize.ljust(22)} #{result['outcome'].humanize}"
    end

    def self.history(runs)
      rows = runs.map do |run|
        [
          run.created_at.strftime("%Y-%m-%d %H:%M"), run.model.ljust(18), run.prompt_version,
          "#{run.count('caught')}/#{run.planted_count}".rjust(6), run.count("wrong_amount").to_s.rjust(6),
          run.wrongly_flagged_count.to_s.rjust(7), dollars(run.cost_usd).rjust(7), ("incomplete" unless run.complete?)
        ].compact.join("  ")
      end
      ["When (UTC)        Model               Prompt    Caught  Wrong  Flagged     Cost", *rows].join("\n")
    end

    def self.dollars(amount)
      format("$%.2f", amount)
    end

    def initialize(run)
      @run = run
    end

    def to_s
      [summary, groups, mistakes].compact.join("\n\n")
    end

    private

    attr_reader :run

    def summary
      lines = [
        "Caught           #{run.count('caught')} of #{run.planted_count} unbilled charges, with the right amount",
        "Wrong amount     #{run.count('wrong_amount')}",
        "Missed           #{run.count('missed')}",
        "Wrongly flagged  #{run.wrongly_flagged_count} (fooled by #{run.count('fooled')} of #{run.trap_count} traps)",
        "Cost             #{self.class.dollars(run.cost_usd)}"
      ]
      lines << "Failed calls     #{run.count('failed')}, left out of the score" if run.count("failed").positive?
      lines << "Not finished     #{run.results.size} of #{run.planned_count} jobs" if run.results.size < run.planned_count
      lines.join("\n")
    end

    def groups
      rows = run.results.group_by { |result| result["group"] }.map do |group, results|
        right = results.count { |result| GOOD.include?(result["outcome"]) }
        "  #{group.humanize.ljust(22)} #{right} of #{results.size} right"
      end
      ["By kind of job", *rows].join("\n")
    end

    def mistakes
      wrong = run.results.reject { |result| GOOD.include?(result["outcome"]) && result["extra"].empty? }
      ["What went wrong", *wrong.map { |result| mistake(result) }].join("\n") if wrong.any?
    end

    def mistake(result)
      lines = ["  #{result['reference']} (#{result['group'].humanize(capitalize: false)}): #{result['outcome'].humanize(capitalize: false)}"]
      lines << "    Error:    #{result['error']}" if result["error"]
      lines << "    Expected: #{charges(result['expected'])}"
      lines << "    Found:    #{charges(result['found'])}" unless result["error"]
      result["found"].each { |finding| lines << "    Claude:   #{finding['explanation']}" }
      lines << "    #{result['rejected']} rejected by Ruby's checks" if result["rejected"].positive?
      lines.join("\n")
    end

    def charges(list)
      return "nothing" if list.empty?

      list.map { |charge| "#{charge['charge_type'].humanize(capitalize: false)}, #{charge['amount']} cr" }.join("; ")
    end
  end
end
