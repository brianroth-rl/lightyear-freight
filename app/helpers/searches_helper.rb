module SearchesHelper
  SEARCH_HEADINGS = { destinations: "Star systems", accounts: "Accounts", pilots: "Pilots", jobs: "Jobs", invoices: "Invoices" }.freeze

  def search_result_name(record)
    case record
    when Job then record.reference
    when Invoice then record.number
    else record.name
    end
  end

  # A few words to tell one from another.
  def search_result_details(record)
    case record
    when Job then "#{record.cargo} for #{record.customer.name}, #{record.origin} to #{record.destination}"
    when Invoice then "#{record.job.customer.name}, due #{short_date(record.due_on)}"
    when Account then [record.industry, record.home_system].compact_blank.join(", ")
    when Pilot then record.ship_name
    when Destination then record.region
    end
  end

  def search_result_badge(record)
    case record
    when Job then job_status_badge(record)
    when Invoice then invoice_badge(record)
    end
  end

  # That kind's own list, looking for the same words. Jobs and invoices would otherwise open on the current ones.
  def all_results_path(found, term)
    list = { status: "all" } if found.kind.in?(%i[jobs invoices])
    polymorphic_path(found.kind, q: { found.filter => term }, **list.to_h)
  end
end
