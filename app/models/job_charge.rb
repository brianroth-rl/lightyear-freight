# Something we had to pay while a job was in progress, such as a bribe or an extra docking fee. It goes on
# the invoice when the job is delivered.
class JobCharge < ApplicationRecord
  belongs_to :job

  enum :charge_type, { bribe: 0, docking_fee: 1, other_fee: 2 }, validate: true

  validates :description, presence: true, length: { maximum: 255 }
  validates :amount, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 1_000_000 }

  # Saves the charge, and a note for reviews to read. Returns :added, :invalid or :finished.
  # The lock stops a charge being added while the job is being delivered, which would leave it
  # off the invoice.
  def record
    job.with_lock do
      next :finished unless job.in_progress?
      next :invalid unless save

      job.notes.create!(source: :additional_charge, author_name: "System", body: "#{FeeSchedule.label(charge_type)} of #{amount} cr: #{description}")
      :added
    end
  end
end
