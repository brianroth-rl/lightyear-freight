module Drafting
  # What it cost, and the event Ruby made up for it, if any.
  Draft = Data.define(:cost_usd, :invented) do
    def initialize(cost_usd:, invented: nil) = super
  end
end
