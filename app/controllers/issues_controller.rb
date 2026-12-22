class IssuesController < ApplicationController
  DECISIONS = %w[open accepted dismissed].freeze

  # The home page
  def index
    @last_run = RuleRun.last
    @simulation = Simulation.current
    @status = params[:status].presence_in(DECISIONS) || "open"
    @issues = Issue.where(status: @status).includes(job: %i[customer invoice]).ranked.page(params[:page])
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
      redirect_to root_path, notice: "#{@issue.job.reference}: #{notice_for(@issue)}"
    else
      @issue.restore_attributes(["status"])
      render :show, status: :unprocessable_content
    end
  end

  private

  def issue_params
    params.require(:issue).permit(:status, :dismissal_reason)
  end

  def notice_for(issue)
    issue.open? ? "issue reopened." : "issue #{issue.status}."
  end
end
