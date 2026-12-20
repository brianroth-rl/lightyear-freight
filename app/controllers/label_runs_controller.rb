class LabelRunsController < ApplicationController
  def create
    waiting = JobLabel.jobs_to_label.size
    return redirect_to pricing_path, notice: "Every job with notes is already labelled." if waiting.zero?

    run = LabelRun.start(model: Rails.configuration.x.claude.label_model, planned_count: waiting)
    LabelNotesJob.perform_later(run.id) if run
    redirect_to pricing_path
  end
end
