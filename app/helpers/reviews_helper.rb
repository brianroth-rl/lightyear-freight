module ReviewsHelper
  def review_summary(review)
    return "Waiting for Claude" if review.pending?
    return "Stopped without an answer" if review.stuck?
    return "Failed" if review.failed?

    found = review.findings.count { |finding| finding["problem"].nil? }
    found.zero? ? "Nothing found" : "Found #{pluralize(found, 'unbilled charge')}"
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
