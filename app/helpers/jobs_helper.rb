module JobsHelper
  CAUSES = {
    "customer" => "caused by the customer", "station" => "caused by the station", "us" => "caused by us", "unclear" => "cause unclear"
  }.freeze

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

  def label_details(event)
    amount = event["quantity"] && pluralize(number_with_precision(event["quantity"], precision: 2, strip_insignificant_zeros: true),
                                            event["what"] == "storage" ? "day" : "hour")
    [amount, CAUSES[event["cause"]]].compact.join(", ")
  end
end
