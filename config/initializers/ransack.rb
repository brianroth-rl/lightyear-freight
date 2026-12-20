Ransack.configure do |config|
  # A date filter that includes the whole of that day, even though the column has a time.
  config.add_predicate "by", arel_predicate: "lt", formatter: ->(date) { date + 1.day }, type: :date
end
