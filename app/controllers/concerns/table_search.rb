# Filtering and sorting for tables, from the q in the address.
module TableSearch
  private

  def table_search(records, filters:, sort:)
    given = params[:q].respond_to?(:permit) ? params[:q].permit(:s, *filters) : {}
    search = records.ransack(given)
    search.sorts = sort if search.sorts.empty?
    search
  end

  # The id keeps the order steady between pages when rows tie.
  def table_page(records)
    records.order(id: :desc).page(params[:page])
  end
end
