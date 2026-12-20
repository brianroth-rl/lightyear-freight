class InvoicesController < ApplicationController
  def show
    @invoice = Invoice.includes(:lines, job: %i[customer pilot]).find_by!(number: params[:id])
  end
end
