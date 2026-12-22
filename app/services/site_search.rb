# Looks for a few words in everything that has a page of its own.
class SiteSearch
  # `filter` is the search box on that kind's own list, so "See all" there finds the same ones.
  Results = Data.define(:kind, :filter, :records, :total)

  SHOWN = 5
  FILTERS = {
    destinations: :name_or_known_for_cont,
    accounts: :name_or_contact_name_or_item_names_cont,
    # Not by ship, or "hutt" would find everyone who flies a shuttle. There are few enough pilots to show them all.
    pilots: :name_cont,
    jobs: :reference_or_cargo_or_customer_name_or_pilot_name_cont,
    invoices: :number_or_job_reference_or_job_customer_name_cont
  }.freeze
  NEWEST_FIRST = { jobs: "promised_at desc", invoices: "issued_on desc" }.freeze

  def initialize(term)
    @term = term
  end

  # The one with exactly this name or number, or the only one that matches at all. Otherwise nil.
  def only_match
    exact = exact_matches
    return exact.first if exact.one?

    results.first.records.first if results.sum(&:total) == 1
  end

  # What was found, by kind. Kinds with nothing are left out.
  def results
    @results ||= FILTERS.map { |kind, filter| find(kind, filter) }.select { |found| found.total.positive? }
  end

  private

  def exact_matches
    [Job.find_by(reference: @term), Invoice.find_by(number: @term), *[Account, Pilot, Destination].map { |model| model.find_by(name: @term) }].compact
  end

  def find(kind, filter)
    search = kind.to_s.classify.constantize.ransack(filter => @term)
    search.sorts = NEWEST_FIRST.fetch(kind, "name asc")
    Results.new(kind:, filter:, records: search.result.limit(kind == :pilots ? nil : SHOWN).to_a, total: search.result.count)
  end
end
