# The one place to change which model does the reviews. Prices are US dollars per million tokens.
Rails.application.config.x.claude.model = "claude-opus-5-5"
# Labelling is a much simpler task, repeated many times. rake claude:score_labels compares models.
Rails.application.config.x.claude.label_model = "claude-haiku-5-5"
Rails.application.config.x.claude.prices = {
  "claude-opus-5-5" => { input: 4.00, output: 20.00 },
  "claude-sonnet-5-5" => { input: 2.00, output: 10.00 },
  "claude-haiku-5-5" => { input: 0.10, output: 0.50 }
}.freeze
