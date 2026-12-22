# Finds problems that can be worked out from the data alone, with no AI.
#
# Safe to run as often as you like. It never touches an issue the manager has already
# accepted or dismissed. Returns a RuleRun saying what changed.
class RuleChecks
  # The home page is about today, so a job delivered late long ago is history, not an issue.
  LATE_JOBS_SINCE = 4.months
  LOCK_WAIT_SECONDS = 10

  Finding = Data.define(:job_id, :kind, :evidence, :amount, :arose_at) do
    def key
      [job_id, kind]
    end
  end

  # Runs one at a time. Otherwise a slow run could undo a newer one, such as by reopening an issue
  # about an invoice that has just been paid.
  def call(started_by: :button)
    one_at_a_time { check(started_by) }
  end

  private

  def one_at_a_time
    connection = Issue.connection
    lock = "rule_checks_#{connection.current_database}"
    raise "The rules are already running" unless connection.get_advisory_lock(lock, LOCK_WAIT_SECONDS)

    begin
      yield
    ensure
      connection.release_advisory_lock(lock)
    end
  end

  def check(started_by)
    findings = (late_jobs + at_risk_jobs + overdue_invoices + missing_invoices).index_by(&:key)
    existing = Issue.where(kind: Issue::RULE_KINDS).index_by { |issue| [issue.job_id, issue.kind] }

    opened_count = findings.count { |key, finding| record(finding, existing[key]) }
    resolved_count = existing.except(*findings.keys).values.count { |issue| resolve(issue) }

    RuleRun.create!(opened_count:, resolved_count:, started_by:)
  end

  # Checks again under a lock, in case the manager has just accepted or dismissed it.
  def resolve(issue)
    issue.open? && issue.with_lock { issue.open? && issue.resolved! }
  end

  def late_jobs
    Job.late.where("jobs.delivered_at IS NULL OR jobs.promised_at >= ?", LATE_JOBS_SINCE.ago).map do |job|
      outcome = job.delivered? ? "delivered #{date(job.delivered_at)}" : "still #{job.status.humanize(capitalize: false)}"
      Finding.new(
        job_id: job.id, kind: "late_job", amount: nil, arose_at: job.promised_at,
        evidence: "Promised for #{date(job.promised_at)}, #{outcome}."
      )
    end
  end

  # Once the promised time passes, the job is late instead and this warning is resolved.
  def at_risk_jobs
    AtRiskJobs.new.call.map do |job, evidence|
      Finding.new(job_id: job.id, kind: "at_risk", amount: nil, arose_at: job.promised_at, evidence:)
    end
  end

  def overdue_invoices
    Invoice.overdue.includes(:lines).map do |invoice|
      Finding.new(
        job_id: invoice.job_id, kind: "overdue_invoice", amount: invoice.total, arose_at: invoice.due_on.in_time_zone,
        evidence: "#{invoice.number} was due on #{date(invoice.due_on)} and hasn't been paid."
      )
    end
  end

  def missing_invoices
    Job.delivered.where.missing(:invoice).map do |job|
      Finding.new(
        job_id: job.id, kind: "missing_invoice", amount: job.total_price, arose_at: job.delivered_at,
        evidence: "Delivered on #{date(job.delivered_at)}, but never invoiced. The amount is the quoted price."
      )
    end
  end

  # True when this puts an issue on the list that wasn't there before.
  def record(finding, issue)
    return Issue.create!(finding.to_h).present? if issue.nil?
    return false if issue.accepted? || issue.dismissed?

    reopening = issue.resolved?
    issue.update!(status: :open, evidence: finding.evidence, amount: finding.amount, arose_at: finding.arose_at)
    reopening
  rescue ActiveRecord::RecordNotUnique
    # A double click recorded the same issue a moment earlier.
    false
  end

  def date(time)
    time.strftime("%-d %b %Y")
  end
end
