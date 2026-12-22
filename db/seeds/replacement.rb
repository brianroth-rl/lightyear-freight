require_relative "generator"

module Seeds
  # Swaps the accounts, jobs and everything about them for a fresh history. It keeps the pilots, star systems, lanes,
  # system charges, sellers and their items, and the automatic review settings. All or nothing: a failure changes nothing.
  class Replacement
    # In an order that never leaves a record pointing at one that has gone.
    REPLACED = [
      BookingMessage, Booking, PaymentReminder, InvoiceLine, Invoice, Issue, AutoReview, Review,
      Note, JobEvent, JobCharge, Job, ScoreRun, BookingScoreRun
    ].freeze

    def initialize(today: Date.current)
      @today = today
    end

    def call
      ActiveRecord::Base.transaction do
        REPLACED.each(&:delete_all)
        Account.where.not(name: Generator.sellers.pluck("name")).find_each(&:destroy!)
        Generator.new(today: @today).call
      end
      # So the home page and the reminders match straight away.
      RuleChecks.new.call
      PaymentRemindersJob.new.perform
    end
  end
end
