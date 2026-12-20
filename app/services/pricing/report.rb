module Pricing
  # The last 12 months, and the 12 months before for comparison.
  class Report
    YEAR = 365
    Entry = Data.define(:name, :figures, :before, :main_customer)

    def initialize(today: Date.current)
      @today = today
    end

    # [this year, the year before]
    def customer(customer)
      [by_customer[customer.id], by_customer_before[customer.id]]
    end

    # Most expensive first. name is the Customer.
    def flagged_customers
      flagged = by_customer.all.select { |_id, figures| figures.flagged? }
      customers = Customer.where(id: flagged.keys).index_by(&:id)
      flagged.map { |id, figures| Entry.new(name: customers.fetch(id), figures:, before: by_customer_before[id], main_customer: nil) }
             .sort_by { |entry| -entry.figures.excess }
    end

    def destinations
      before = Comparison.new(last_year, by: :destination)
      Comparison.new(this_year, by: :destination).all
                .map { |name, figures| Entry.new(name:, figures:, before: before[name], main_customer: main_customer(figures)) }
                .sort_by { |entry| -entry.figures.excess }
    end

    private

    # If most jobs to a place are for one customer, there is no telling which of them is the problem.
    def main_customer(figures)
      customer, rows = figures.rows.group_by { |row| row.job.customer }.max_by { |_customer, theirs| theirs.size }
      customer if rows.size > figures.size / 2.0
    end

    def by_customer
      @by_customer ||= Comparison.new(this_year, by: :customer_id)
    end

    def by_customer_before
      @by_customer_before ||= Comparison.new(last_year, by: :customer_id)
    end

    def this_year
      @this_year ||= costs((@today - YEAR).beginning_of_day..)
    end

    def last_year
      @last_year ||= costs((@today - (YEAR * 2)).beginning_of_day...(@today - YEAR).beginning_of_day)
    end

    def costs(period)
      jobs = Job.delivered.where(delivered_at: period).includes(:customer, :events, invoice: :lines).to_a
      # Only the events: the rest of a label is large and isn't needed.
      events = JobLabel.where(job_id: jobs.map(&:id)).pluck(:job_id, :events).to_h
      jobs.map { |job| JobCost.new(job, events.fetch(job.id, []).reject { |event| event["problem"] }) }
    end
  end
end
