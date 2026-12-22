module IssuesHelper
  # Each tile on the home page: what it shows when chosen, its label and its figure.
  def issue_tiles(counts, recoverable_revenue)
    {
      "recoverable" => ["Recoverable revenue", credits(recoverable_revenue)],
      "unbilled_charge" => ["Omitted charges", counts.fetch("unbilled_charge", 0)],
      "overdue_invoice" => ["Past due invoices", counts.fetch("overdue_invoice", 0)],
      "missing_invoice" => ["Uninvoiced deliveries", counts.fetch("missing_invoice", 0)],
      "late_job" => ["Late deliveries", counts.fetch("late_job", 0)],
      "at_risk" => ["Jobs at risk", counts.fetch("at_risk", 0)]
    }
  end

  # Such as "late deliveries", for the middle of a sentence.
  def issue_kind_label(kind)
    kind == "recoverable" ? "issues with an amount" : issue_tiles({}, 0).fetch(kind).first.downcase
  end
end
