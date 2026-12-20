module JobsHelper
  # A table heading that sorts by a column, or a plain one if there is no search.
  def sortable_heading(search, label, column)
    return tag.th(label) if search.nil?

    sort = search.sorts.first
    direction = sort.dir if sort&.name == column.to_s
    # Sorting goes back to page 1.
    link = sort_link(search, column, label, page: nil, class: "link link-hover whitespace-nowrap")
    tag.th(link, "aria-sort": { "asc" => "ascending", "desc" => "descending" }[direction])
  end

  # Links to the same filters with another status.
  def jobs_with_status_path(status)
    jobs_path(status:, q: request.query_parameters["q"].presence)
  end
end
