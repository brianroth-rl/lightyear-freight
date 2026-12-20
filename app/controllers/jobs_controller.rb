class JobsController < ApplicationController
  def index
    @status = params[:status].presence_in(Job.statuses.keys)
    @jobs = Job.includes(:customer, :pilot).order(id: :desc).page(params[:page])
    @jobs = @jobs.where(status: @status) if @status
  end

  def show
    @job = Job.includes(:customer, :pilot, invoice: :lines).find_by!(reference: params[:id])
    @note = @job.notes.new
  end
end
