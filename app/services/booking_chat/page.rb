module BookingChat
  # Updates any open page for a booking, through Action Cable.
  class Page
    def initialize(booking)
      @booking = booking
    end

    # The reply so far. It always sends the whole text, so a lost update is put right by the next one.
    def show_text(text)
      Turbo::StreamsChannel.broadcast_update_to(@booking, target: "chat_live", partial: "booking_chats/live", locals: { booking: @booking, text: })
    end

    def show_status
      Turbo::StreamsChannel.broadcast_update_to(@booking, target: "chat_live", partial: "booking_chats/live", locals: { booking: @booking })
    end

    # Adds finished messages, and the booking fields that changed with them, in one go.
    def show_messages(messages, changed_fields:)
      Turbo::StreamsChannel.broadcast_render_to(
        @booking, partial: "booking_chats/progress", locals: { booking: @booking, messages:, changed_fields: }
      )
    end
  end
end
