class Simulator
  # When an invoice gets paid. The same invoice always gets the same luck.
  class Payment
    FORGETS = 0.1
    DAYS_FROM_DUE = (-10..8)
    DAYS_AFTER_REMINDER = (2..7)
    OFFICE_MINUTES = (540..1020) # 09:00 to 17:00

    # Customers who would have paid before `since`, when the simulation was switched on, pay some time after it instead.
    def initialize(invoice, since:)
      @invoice = invoice
      @since = since.to_date
      random = Random.new(Zlib.crc32("payment #{invoice.number}"))
      @forgets = random.rand < FORGETS
      @how_far = random.rand
      @after_reminder = random.rand(DAYS_AFTER_REMINDER)
      @minute = random.rand(OFFICE_MINUTES)
    end

    # Nil if the customer has forgotten, and won't pay until they are reminded.
    def at
      day = [unprompted, prompted].compact.min
      day&.in_time_zone&.+(@minute.minutes)
    end

    private

    def unprompted
      # Somebody decided that it isn't paid after all, so it doesn't get paid again by itself.
      return if @forgets || @invoice.payment_undone_at

      first = [@invoice.due_on + DAYS_FROM_DUE.first, @invoice.issued_on + 1, @since].max
      last = @invoice.due_on + DAYS_FROM_DUE.last
      first + (@how_far * ((last - first).to_i + 1)).floor if first <= last
    end

    def prompted
      sent = @invoice.payment_reminders.select(&:sent?).map(&:decided_at)
      sent.select! { |time| time > @invoice.payment_undone_at } if @invoice.payment_undone_at
      sent.min.to_date + @after_reminder if sent.any?
    end
  end
end
