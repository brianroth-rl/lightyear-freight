module JobsHelper
  CAUSES = {
    "customer" => "caused by the customer", "station" => "caused by the station", "us" => "caused by us", "unclear" => "cause unclear"
  }.freeze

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
