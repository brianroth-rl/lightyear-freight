class Pilot < ApplicationRecord
  include DeliversJobs

  has_many :jobs, dependent: :restrict_with_error

  enum :status, { active: 0, on_leave: 1, grounded: 2 }

  validates :name, :ship_name, presence: true, uniqueness: true

  scope :flying, -> { where(id: Job.in_transit.select(:pilot_id)) }

  # These let the pilots table sort by numbers that aren't columns.
  ransacker(:jobs_count, type: :integer) { Arel.sql("(SELECT COUNT(*) FROM jobs WHERE jobs.pilot_id = pilots.id)") }
  ransacker(:flying_count, type: :integer) do
    Arel.sql("(SELECT COUNT(*) FROM jobs WHERE jobs.pilot_id = pilots.id AND jobs.status = #{Job.statuses['in_transit']})")
  end
  ransacker(:on_time, type: :float) do
    Arel.sql("(SELECT AVG(jobs.delivered_at <= jobs.promised_at) FROM jobs " \
             "WHERE jobs.pilot_id = pilots.id AND jobs.status = #{Job.statuses['delivered']})")
  end

  # What tables may be filtered and sorted by. Ransack refuses anything else.
  def self.ransackable_attributes(_auth_object = nil)
    %w[name ship_name status jobs_count flying_count on_time]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def self.ransackable_scopes(_auth_object = nil)
    %i[flying]
  end
end
