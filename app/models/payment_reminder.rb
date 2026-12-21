# A payment reminder for an overdue invoice, prepared by the app for the manager to approve. Nothing is
# ever emailed: approving one only records it as sent.
#
# waiting    needs a decision
# sent       approved, so its text can't change any more
# dismissed  the manager decided not to send it
# withdrawn  no longer needed, because the invoice was paid or a later reminder took its place
class PaymentReminder < ApplicationRecord
  # How many days overdue an invoice is when each reminder is due.
  STAGES = { "first" => 1, "second" => 14, "final" => 30 }.freeze

  belongs_to :invoice

  enum :stage, { first: 0, second: 1, final: 2 }, prefix: true
  enum :status, { waiting: 0, sent: 1, dismissed: 2, withdrawn: 3 }

  # Browsers send line breaks in a form that would make unchanged text look edited.
  normalizes :body, with: ->(body) { body.gsub("\r\n", "\n").strip }
  normalizes :subject, with: ->(subject) { subject.squish }

  validates :subject, presence: true, length: { maximum: 150 }
  validates :body, presence: true, length: { maximum: 5_000 }
  validates :stage, uniqueness: { scope: :invoice_id }

  def self.ransackable_attributes(_auth_object = nil)
    %w[stage amount prepared_on]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[invoice]
  end

  # The reminder that fits how late the invoice is today, or nil if none is due.
  def self.stage_for(invoice)
    return unless invoice.overdue?

    STAGES.select { |_stage, days| invoice.days_overdue >= days }.keys.last
  end

  # Prepares the reminder this invoice needs now, if it doesn't have it yet. Safe to repeat: it leaves alone
  # anything the manager has edited, sent or dismissed. Everything that changes a reminder locks its invoice
  # first, so one can't be sent while the invoice is being paid.
  def self.prepare(invoice)
    invoice.with_lock do
      stage = stage_for(invoice)
      next if stage.nil?

      invoice.payment_reminders.waiting.where.not(stage:).find_each(&:withdrawn!)
      reminder = invoice.payment_reminders.find_or_initialize_by(stage:)
      reminder.write if reminder.new_record? || reminder.withdrawn? || (reminder.waiting? && !reminder.edited?)
    end
  end

  def write
    self.prepared_on = Date.current unless persisted? && waiting?
    text = PaymentReminderText.new(invoice, stage)
    update!(status: :waiting, edited: false, amount: invoice.total, subject: text.subject, body: text.body)
  end

  # Saves the manager's wording, and marks it as sent if asked. `amount` is the invoice total the manager was
  # shown. If it has changed since, they get to check the wording first.
  # Returns :saved, :invalid, :amount_changed or :closed.
  def revise(text, amount:, send: false)
    change_while(:waiting) do |total|
      assign_attributes(text)
      self.edited ||= subject_changed? || body_changed?
      self.amount = total
      next :amount_changed if amount.to_i != total
      next :invalid if invalid?

      assign_attributes(status: :sent, decided_at: Time.current) if send
      save!
      :saved
    end
  end

  def dismiss
    change_while(:waiting) { update!(status: :dismissed, decided_at: Time.current) && :saved }
  end

  # Puts back a reminder that was dismissed, unless it no longer fits the invoice.
  def restore
    change_while(:dismissed) do
      next :closed unless self.class.stage_for(invoice) == stage

      update!(status: :waiting, decided_at: nil) && :saved
    end
  end

  private

  def change_while(expected)
    invoice.with_lock do
      total = invoice.total
      reload
      status == expected.to_s ? yield(total) : :closed
    end
  end
end
