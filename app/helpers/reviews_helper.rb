module ReviewsHelper
  AUTO_REVIEW_OUTCOMES = {
    "already_reviewed" => "Not needed, already reviewed", "no_notes" => "No notes to read",
    "switched_off" => "Skipped, switched off", "over_limit" => "Skipped, daily limit reached"
  }.freeze

  def auto_review_outcome(auto_review)
    return review_summary(auto_review.review) if auto_review.review
    return "Late. Is the sidekiq-worker container running?" if auto_review.late?

    AUTO_REVIEW_OUTCOMES.fetch(auto_review.status, "Due #{stardate(auto_review.due_at)}")
  end

  # What a job's page says about its automatic review, or nil if the list of reviews says it all.
  def auto_review_message(auto_review)
    case auto_review.status
    when "waiting"
      return "The automatic review is late. Is the sidekiq-worker container running?" if auto_review.late?

      "Claude will review this by itself at #{stardate(auto_review.due_at)}, unless you do it first."
    when "no_notes" then "It wasn't reviewed automatically, because there were no notes an hour after delivery."
    when "switched_off" then "It wasn't reviewed automatically, because automatic reviews had been switched off."
    when "over_limit" then "It wasn't reviewed automatically, because the daily limit had been reached. You can still click Review."
    end
  end

  def review_summary(review)
    return "Waiting for Claude" if review.pending?
    return "Stopped without an answer" if review.stuck?
    return "Failed" if review.failed?

    found = review.findings.count { |finding| finding["problem"].nil? }
    found.zero? ? "Nothing found" : "Found #{pluralize(found, 'omitted charge')}"
  end

  def review_cost(review)
    review.cost_usd ? number_to_currency(review.cost_usd, precision: 4) : "Unknown"
  end

  # The summary of its thinking that Claude sends back with the answer.
  def review_reasoning(review)
    blocks = review.response&.fetch("content", []) || []
    blocks.filter_map { |block| block["thinking"].presence if block["type"] == "thinking" }.join("\n\n")
  end

  def review_text(label, text, open: false)
    tag.details(class: "collapse collapse-arrow border border-base-300 bg-base-200", open:) do
      tag.summary(label, class: "collapse-title font-medium") +
        tag.div(tag.pre(text, class: "whitespace-pre-wrap break-words text-xs"), class: "collapse-content")
    end
  end
end
