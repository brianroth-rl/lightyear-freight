# The chat beside a booking. Replies arrive through Action Cable, not in these responses.
class BookingChatsController < ApplicationController
  NOT_SENT = {
    blank: "Type a message first.", too_long: "That message is too long. The limit is #{BookingMessage::MAX_LENGTH} characters.",
    waiting: "Claude is still replying. Send it again in a moment.", closed: "This booking is already finished.",
    full: "This chat has reached #{HasChat::MAX_MESSAGES} messages. Finish the booking with the form."
  }.freeze

  before_action { @booking = Booking.find(params[:booking_id]) }

  # The page asks for this now and then while it waits, in case it missed a live update.
  def show
    return head :no_content if @booking.chat_waiting? && !@booking.chat_stuck?

    render formats: :turbo_stream
  end

  def create
    result = @booking.say(params[:message].to_s.strip)
    return refuse(NOT_SENT.fetch(result)) unless result == :sent

    BookingChatJob.perform_later(@booking.id, @booking.chat_run)
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to booking_path(@booking) }
    end
  end

  # Tries again after a reply failed.
  def update
    BookingChatJob.perform_later(@booking.id, @booking.chat_run) if @booking.retry_chat
    redirect_to booking_path(@booking)
  end

  private

  def refuse(reason)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.update("chat_notice", reason), status: :unprocessable_content }
      format.html { redirect_to booking_path(@booking), alert: reason }
    end
  end
end
