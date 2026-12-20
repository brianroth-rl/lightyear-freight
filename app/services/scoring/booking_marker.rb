module Scoring
  # Compares the form after Claude's last reply, and that reply, with the answer key.
  #
  #   guessed     filled in something it wasn't told
  #   missed      left out something it was told
  #   wrong       filled in the wrong value
  #   not_said    didn't tell the manager something it should have
  #   made_up     said that a weight needs a certain license, which isn't a rule we have
  #
  # A request is only right if there are no problems at all.
  class BookingMarker
    ABOUT_WEIGHT = /\btons?\b|\bweight\b|\bsize\b|\bheavy (?:load|cargo)\b/i
    MAKES_A_RULE = /\bneeds?\b|\brequire|\bcovers?\b|\ballow|\blimit|\bcalls? for\b|\btoo (?:heavy|much)\b/i
    DENIES_IT = /n't\b|\bno\b|\bnot\b/i

    def initialize(sample)
      @expected = sample.expected
      @mentions = sample.mentions
    end

    def mark(booking, reply)
      problems = @expected.filter_map { |field, value| check(field, value, booking[field]) }
      problems += @mentions.reject { |pattern| reply.match?(/#{pattern}/i) }.map { |pattern| problem("not_said", "reply", pattern, nil) }
      problems += made_up_rules(reply).map { |sentence| problem("made_up", "license", nil, sentence) }
      { "outcome" => problems.empty? ? "right" : "wrong", "problems" => problems }
    end

    private

    def made_up_rules(reply)
      reply.split(/(?<=[.?!])\s+/).select do |sentence|
        sentence.match?(/licen[sc]e/i) && sentence.match?(ABOUT_WEIGHT) && sentence.match?(MAKES_A_RULE) && !sentence.match?(DENIES_IT)
      end
    end

    def check(field, expected, found)
      return if right?(field, expected, found)

      kind = if expected.nil? then "guessed"
             elsif found.nil? then "missed"
             else "wrong"
             end
      problem(kind, BookingChat::UpdateBooking::NAMES.fetch(field), describe(field, expected), describe(field, found))
    end

    def right?(field, expected, found)
      return found.present? if expected == :any
      return found.to_s.downcase.include?(expected.downcase) if field == "cargo" && expected

      expected == found
    end

    def problem(kind, about, expected, found)
      { "kind" => kind, "about" => about, "expected" => expected, "found" => found }
    end

    def describe(field, value)
      return value.to_s.presence if value.nil? || value == :any

      case field
      when "customer_id" then Customer.find(value).name
      when "pilot_id" then Pilot.find(value).name
      when "promised_at" then value.strftime("%Y-%m-%d %H:%M")
      else value.to_s
      end
    end
  end
end
