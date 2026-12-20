module TablesHelper
  # A table heading that sorts by a column.
  def sortable_heading(search, label, column, **options)
    sort = search.sorts.first
    direction = sort.dir if sort&.name == column.to_s
    # Sorting goes back to page 1.
    link = sort_link(search, column, label, page: nil, class: "link link-hover whitespace-nowrap")
    tag.th(link, "aria-sort": { "asc" => "ascending", "desc" => "descending" }[direction], **options)
  end

  def filtered?(search)
    search.conditions.any? || search.klass.ransackable_scopes.any? { |scope| search.public_send(scope) }
  end
end
