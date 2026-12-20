# One message in a booking's chat, exactly as it was sent to Claude or came back. What the manager
# wrote is also in `typed`. The results of Claude's lookups are sent as messages too, with no `typed`.
class BookingMessage < ApplicationRecord
  MAX_LENGTH = 10_000

  belongs_to :booking

  enum :role, { user: 0, assistant: 1 }

  validates :typed, length: { maximum: MAX_LENGTH }

  scope :typed, -> { where.not(typed: nil) }
  # An answer that was refused or cut off is kept for its cost, but isn't part of the conversation.
  scope :usable, -> { where(usable: true) }
  scope :in_order, -> { order(:id) }

  def blocks(type)
    content.select { |block| block["type"] == type }
  end
end
