class BookingChatJob < ApplicationJob
  queue_as :default
  # Every attempt can cost money, so a failed reply waits for the manager to try again.
  sidekiq_options retry: false

  def perform(booking_id, run)
    BookingChat::Reply.new(Booking.find(booking_id), run).call
  end
end
