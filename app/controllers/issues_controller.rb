class IssuesController < ApplicationController
  DECISIONS = %w[open accepted dismissed].freeze
  # What the tiles on the home page show: one kind of issue, or every issue with an amount.
  KINDS = [*Issue.kinds.keys, "recoverable"].freeze

  before_action { @kind = params[:kind].presence_in(KINDS) }

  # The home page
  def index
    @last_run = RuleRun.last
    @simulation = Simulation.current
    @status = params[:status].presence_in(DECISIONS) || "open"
    @issues = issues_of_kind.where(status: @status).includes(job: %i[customer invoice]).ranked.page(params[:page])
    @open_counts = Issue.open.group(:kind).count
    @reminders_waiting = PaymentReminder.waiting.count
    @recoverable_revenue = Issue.open.sum(:amount)
  end

  def show
    @issue = Issue.includes(job: %i[customer pilot]).find(params[:id])
  end

  def update
    @issue = Issue.find(params[:id])
    return head :unprocessable_content unless issue_params[:status].in?(DECISIONS)

    if @issue.update(issue_params)
      redirect_to root_path(kind: @kind), notice: "#{@issue.job.reference}: #{notice_for(@issue)}"
    else
      @issue.restore_attributes(["status"])
      render :show, status: :unprocessable_content
    end
  end

  private

  def issues_of_kind
    case @kind
    when nil then Issue.all
    when "recoverable" then Issue.where.not(amount: nil)
    else Issue.where(kind: @kind)
    end
  end

  def issue_params
    params.require(:issue).permit(:status, :dismissal_reason)
  end

  def notice_for(issue)
    issue.open? ? "issue reopened." : "issue #{issue.status}."
  end
end
