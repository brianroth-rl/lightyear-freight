class Invoice < ApplicationRecord
  belongs_to :job
  has_many :lines, class_name: "InvoiceLine", dependent: :destroy
  has_many :payment_reminders, dependent: :destroy

  validates :number, presence: true, uniqueness: true
  validates :issued_on, :due_on, presence: true
  validates :paid_on, presence: true, on: :payment
  validate :paid_at_a_possible_time, if: :paid_on_changed?

  # In the same transaction, so a reminder can't be sent for an invoice that has just been paid.
  after_save :withdraw_reminders, if: -> { saved_change_to_paid_on? && paid? }

  scope :unpaid, -> { where(paid_on: nil) }
  scope :overdue, -> { unpaid.where(due_on: ...Date.current) }

  # What these invoices come to.
  def self.billed
    InvoiceLine.where(invoice_id: select(:id)).sum(:amount)
  end

  # Finds an invoice by number, with everything its page shows.
  def self.for_page(number)
    includes(:lines, job: %i[customer pilot]).find_by!(number:)
  end

  # Keep this in step with #paid? and #overdue?
  ransacker :status, type: :string do |parent|
    invoices = parent.table
    Arel::Nodes::Case.new
                     .when(invoices[:paid_on].not_eq(nil)).then(Arel::Nodes.build_quoted("paid"))
                     .when(invoices[:due_on].lt(Date.current)).then(Arel::Nodes.build_quoted("overdue"))
                     .else(Arel::Nodes.build_quoted("unpaid"))
  end

  ransacker(:total, type: :integer) { Arel.sql("(SELECT COALESCE(SUM(amount), 0) FROM invoice_lines WHERE invoice_id = invoices.id)") }

  def self.ransackable_attributes(_auth_object = nil)
    %w[number issued_on due_on status total]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[job]
  end

  # Adds the charge, and a note on the job saying so. Returns :added, :invalid or :paid.
  # The lock stops a charge being added while the invoice is being marked as paid.
  def add_charge(line)
    with_lock do
      next :paid if paid?
      next :invalid unless line.save(context: :by_hand)

      job.notes.create!(source: :system_note, author_name: "System", body: charge_note(line))
      :added
    end
  end

  def to_param
    number
  end

  def total
    lines.sum(&:amount)
  end

  def paid?
    paid_on.present?
  end

  # Due today is not overdue yet.
  def overdue?
    !paid? && due_on < Date.current
  end

  def days_overdue
    overdue? ? (Date.current - due_on).to_i : 0
  end

  private

  def withdraw_reminders
    payment_reminders.waiting.find_each(&:withdrawn!)
  end

  def charge_note(line)
    type = FeeSchedule.label(line.charge_type)
    description = line.description == type ? "" : ": #{line.description}"
    "#{type} charge of #{line.amount} cr added to #{number}#{description}"
  end

  def paid_at_a_possible_time
    return if paid_on.nil?

    errors.add(:paid_on, "can't be in the future") if paid_on > Date.current
    errors.add(:paid_on, "can't be before the invoice was issued") if issued_on && paid_on < issued_on
  end
end
