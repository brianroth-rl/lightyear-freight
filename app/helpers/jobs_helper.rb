module JobsHelper
  # Links to the same filters with another status.
  def jobs_with_status_path(status)
    jobs_path(status:, q: request.query_parameters["q"].presence)
  end
end
