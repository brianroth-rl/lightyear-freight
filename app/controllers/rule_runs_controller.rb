class RuleRunsController < ApplicationController
  def create
    run = RuleChecks.new.call

    redirect_to root_path, notice: "Rules run: #{run.opened_count} new, #{run.resolved_count} resolved."
  end
end
