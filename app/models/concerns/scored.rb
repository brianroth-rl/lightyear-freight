# Shared by the three kinds of score run. Each result is a hash that includes outcome and cost_usd.
module Scored
  extend ActiveSupport::Concern

  included do
    attribute :results, default: -> { [] }
    validates :model, :prompt_version, :instructions, presence: true
  end

  def add(result)
    update!(results: results + [result])
  end

  def count(outcome)
    results.count { |result| result["outcome"] == outcome }
  end

  def cost_usd
    results.sum { |result| result["cost_usd"].to_f }
  end

  def complete?
    results.size == planned_count && count("failed").zero?
  end
end
