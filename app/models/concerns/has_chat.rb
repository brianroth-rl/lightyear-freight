# The chat with Claude beside a booking. The manager's message is saved here, and BookingChatJob
# gets the reply.
module HasChat
  extend ActiveSupport::Concern

  MAX_MESSAGES = 30
  # Longer than one call to Claude can take, so the worker must have stopped.
  STUCK_AFTER = 4.minutes

  included do
    has_many :messages, class_name: "BookingMessage", dependent: :destroy
    enum :chat_status, { idle: 0, waiting: 1, failed: 2 }, prefix: :chat
  end

  # Returns :sent, or why it wasn't: :blank, :too_long, :closed, :waiting or :full.
  def say(text)
    return :blank if text.blank?
    return :too_long if text.length > BookingMessage::MAX_LENGTH

    with_lock do
      next :closed unless open?
      next :waiting if chat_waiting? && !chat_stuck?
      next :full if messages.typed.count >= MAX_MESSAGES

      messages.create!(role: :user, typed: text, content: BookingChat::Prompt.new(self).message(text))
      # Claude checks that these haven't changed since it last replied, so each chat keeps its own copy.
      self.chat_setup ||= BookingChat::Prompt.setup
      start_reply
      :sent
    end
  end

  # Asks for the reply again, from where the last try stopped.
  def retry_chat
    with_lock { start_reply if open? && (chat_failed? || chat_stuck?) }
  end

  def chat_stuck?
    chat_waiting? && chat_active_at < STUCK_AFTER.ago
  end

  def chat_cost
    messages.sum(:cost_usd)
  end

  # False once the booking is finished, or a newer try has taken over from this one.
  def chat_run_current?(run)
    reload
    open? && chat_waiting? && chat_run == run
  end

  private

  def start_reply
    update!(chat_status: :waiting, chat_error: nil, chat_active_at: Time.current, chat_run: chat_run + 1)
  end
end
