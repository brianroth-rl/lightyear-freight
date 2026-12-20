module DestinationsHelper
  # A system's name, linked to its page if it has one.
  def destination_link(name)
    # Rails remembers the answer for the rest of the request, so a whole table needs one query.
    return name unless Destination.pluck(:name).include?(name)

    link_to name, destination_path(name.parameterize), class: "link link-hover"
  end

  def route_with_link(job)
    safe_join([job.origin, " → ", destination_link(job.destination)])
  end
end
