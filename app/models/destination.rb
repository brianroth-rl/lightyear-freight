# A system we deliver to. Jobs keep the system's name as text, so that is what links the two.
class Destination < ApplicationRecord
  include DeliversJobs

  has_many :jobs, primary_key: :name, foreign_key: :destination, inverse_of: false, dependent: :restrict_with_error

  validates :name, presence: true, uniqueness: true
  validates :region, presence: true

  scope :in_progress, -> { where(name: Job.in_progress.select(:destination)) }

  # These let the destinations table sort by numbers that aren't columns.
  ransacker(:jobs_count, type: :integer) { Arel.sql("(SELECT COUNT(*) FROM jobs WHERE jobs.destination = destinations.name)") }
  ransacker(:in_progress_count, type: :integer) do
    Arel.sql("(SELECT COUNT(*) FROM jobs WHERE jobs.destination = destinations.name " \
             "AND jobs.status IN (#{Job.statuses.values_at('scheduled', 'in_transit').join(', ')}))")
  end
  ransacker(:tons_delivered, type: :integer) do
    Arel.sql("(SELECT COALESCE(SUM(jobs.mass_tonnes), 0) FROM jobs " \
             "WHERE jobs.destination = destinations.name AND jobs.status = #{Job.statuses['delivered']})")
  end
  ransacker(:on_time, type: :float) do
    Arel.sql("(SELECT AVG(jobs.delivered_at <= jobs.promised_at) FROM jobs " \
             "WHERE jobs.destination = destinations.name AND jobs.status = #{Job.statuses['delivered']})")
  end

  # What tables may be filtered and sorted by. Ransack refuses anything else.
  def self.ransackable_attributes(_auth_object = nil)
    %w[name region known_for jobs_count in_progress_count tons_delivered on_time]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def self.ransackable_scopes(_auth_object = nil)
    %i[in_progress]
  end

  # "Ord Mantell" is ord-mantell in the address. MySQL ignores capitals when it compares names.
  def self.from_param(param)
    find_by!(name: param.tr("-", " "))
  end

  def to_param
    name.parameterize
  end

  def amount_billed
    InvoiceLine.joins(invoice: :job).where(jobs: { destination: name }).sum(:amount)
  end
end
