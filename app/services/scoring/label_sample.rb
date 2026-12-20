require Rails.root.join("db/seeds/history")

module Scoring
  # The same 135 jobs every time: the 35 marked jobs, whose notes are the most varied, and 100 from
  # the history, chosen to cover every kind of event and as many different notes as possible.
  class LabelSample
    Item = Data.define(:reference, :truth, :notes_count)

    QUOTAS = {
      %w[waiting customer] => 35, %w[waiting station] => 18, %w[waiting us] => 12,
      %w[redelivery customer] => 5, %w[special_handling customer] => 3, %w[storage customer] => 3, nil => 24
    }.freeze

    def self.items
      marked = Seeds::Generator.scenarios.map do |scenario|
        Item.new(reference: scenario["reference"], truth: scenario["happened"], notes_count: scenario["notes"].size)
      end
      marked + history.map { |entry| Item.new(reference: entry.job[:reference], truth: entry.truth, notes_count: entry.notes.size) }
    end

    def self.history
      usable = Seeds::History.new.plan.select { |entry| usable?(entry) }
      # If nobody wrote the problem down, the right label is nothing.
      usable.map! { |entry| entry.noted ? entry : entry.with(truth: nil) }
      groups = usable.group_by { |entry| entry.truth&.values_at("event", "cause") }
      QUOTAS.flat_map { |kind, quota| varied(groups.fetch(kind, [])).first(quota) }
    end

    # Leaves out jobs where the note doesn't say who was to blame. Also leaves out jobs where nobody
    # wrote the problem down, unless they must be included, because other notes may hint at it.
    def self.usable?(entry)
      return false if entry.templates.empty? || entry.templates.any? { |template| template["unclear"] }

      entry.noted || must_score?(entry)
    end

    def self.must_score?(entry)
      entry.templates.any? { |template| template["always_score"] }
    end

    # Notes that must be included come first, then one job for each different note, then a second, and so on.
    def self.varied(entries)
      seen = Hash.new(0)
      entries.sort_by do |entry|
        round = must_score?(entry) ? 0 : (seen[entry.templates.first["body"]] += 1)
        [round, entry.job[:reference]]
      end
    end

    private_class_method :history, :usable?, :must_score?, :varied
  end
end
