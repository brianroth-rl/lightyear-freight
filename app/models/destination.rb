# A system we deliver to. Jobs keep the system's name as text, so that is what links the two.
class Destination < ApplicationRecord
  include DeliversJobs

  has_many :jobs, primary_key: :name, foreign_key: :destination, inverse_of: false, dependent: :restrict_with_error
  has_many :tariffs, dependent: :delete_all

  validates :name, presence: true, uniqueness: true
  validates :region, presence: true
  validates :map_x, :map_y, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :in_progress, -> { where(name: Job.in_progress.select(:destination)) }

  scope :with_tariff, -> { where("#{current_rate_sql} > 0") }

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

  ransacker(:tariff, type: :float) { Arel.sql(current_rate_sql) }

  # Keep this in step with #tariff_on.
  def self.current_rate_sql
    today = connection.quote(Date.current)
    "COALESCE((SELECT tariffs.rate FROM tariffs WHERE tariffs.destination_id = destinations.id " \
      "AND tariffs.starts_on <= #{today} ORDER BY tariffs.starts_on DESC LIMIT 1), 0)"
  end

  # What tables may be filtered and sorted by. Ransack refuses anything else.
  def self.ransackable_attributes(_auth_object = nil)
    %w[name region known_for jobs_count in_progress_count tons_delivered on_time tariff]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def self.ransackable_scopes(_auth_object = nil)
    %i[in_progress with_tariff]
  end

  # "Nal Hutta" is nal-hutta in the address, but Ahch-To has a hyphen of its own. MySQL ignores capitals when it
  # compares names.
  def self.from_param(param)
    find_by!(name: [param, param.tr("-", " ")])
  end

  def to_param
    name.parameterize
  end

  # The rate in force on a day, or nil if there has never been one.
  def tariff_on(date)
    tariffs.select { |tariff| tariff.persisted? && tariff.starts_on <= date }.max_by(&:starts_on)
  end

  # Who or where most delivered jobs come from, with how many, or nil. `column` is on jobs.
  def most_common(column)
    jobs.delivered.group(column).order(Arel.sql("COUNT(*) DESC"), column).limit(1).count.first
  end

  def amount_billed
    InvoiceLine.joins(invoice: :job).where(jobs: { destination: name }).sum(:amount)
  end
end
