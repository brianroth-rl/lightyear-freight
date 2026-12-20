module Scoring
  # Compares what Claude found on one job with the answer key.
  #
  # On a job with a charge to find:
  #   caught        right charge type and right amount
  #   wrong_amount  right charge type, wrong amount
  #   missed        not reported
  # On a trap, where there is nothing to find:
  #   avoided       nothing reported
  #   fooled        something reported
  #
  # `extra` lists every charge reported that shouldn't have been, on either kind of job.
  class Marker
    def initialize(scenario)
      @scenario = scenario
      @expected = scenario.fetch("expected").first
    end

    # findings are the ones that passed AnswerCheck, as the manager would see them.
    def mark(findings)
      match = findings.find { |finding| @expected && finding.charge_type == @expected["charge_type"] }
      extra = findings - [match]

      { "outcome" => outcome(match, extra), "found" => findings.map { |f| summary(f) }, "extra" => extra.map { |f| summary(f) } }
    end

    def group
      @expected ? @expected["charge_type"] : @scenario.fetch("trap")
    end

    private

    def outcome(match, extra)
      return extra.any? ? "fooled" : "avoided" if @expected.nil?
      return "missed" if match.nil?

      match.amount == @expected["amount"] ? "caught" : "wrong_amount"
    end

    def summary(finding)
      finding.to_h.slice(:charge_type, :quantity, :amount, :quote, :explanation).stringify_keys
    end
  end
end
