# The search box in the top bar. It goes straight to a job, invoice, account, pilot or star system if that is clearly what
# was meant. Otherwise it lists what was found.
class SearchesController < ApplicationController
  def show
    @term = params[:term].to_s.squish.first(100)
    return if @term.blank?

    search = SiteSearch.new(@term)
    match = search.only_match
    return redirect_to(match) if match

    @results = search.results
  end
end
