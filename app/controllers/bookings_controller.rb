class BookingsController < ApplicationController
  before_action :set_booking, except: :create

  # Uses an empty booking again if there is one, so looking at the page doesn't leave empty ones behind.
  def create
    redirect_to booking_path(Booking.open.untouched.first || Booking.create!)
  end

  def show; end

  # The form sends everything when the manager clicks a button. The page also sends each field by
  # itself as soon as it is changed, and gets back only what that affects.
  def update
    @booking.with_lock do
      suggested = @booking.change_by_hand(params.require(:booking).permit(*Booking::FIELDS))
      next book(suggested) if params[:book]

      saved = @booking.open? && @booking.save
      next render_changes(saved) if request.format.turbo_stream?
      next redirect_to booking_path(@booking), notice: "Booking saved." if saved

      render :show, status: :unprocessable_entity
    end
  end

  def destroy
    @booking.discarded!
    redirect_to jobs_path, notice: "Booking discarded."
  end

  private

  def set_booking
    @booking = Booking.find(params[:id])
    return if @booking.open?

    redirect_to @booking.job ? job_path(@booking.job) : jobs_path, alert: "That booking is already #{@booking.status}."
  end

  def render_changes(saved)
    @sent = params[:booking].keys & Booking::FIELDS
    @changed_fields = saved ? @booking.saved_changes.keys & Booking::FIELDS : []
    render :update, formats: :turbo_stream, status: saved ? :ok : :unprocessable_entity
  end

  # Never books at a price the manager hasn't seen.
  def book(suggested)
    if suggested
      @booking.valid?(:book)
      @booking.errors.add(:quoted_price, "has been filled in with the suggested price. Check it, then book the job")
      return render :show, status: :unprocessable_entity
    end

    case @booking.book(seen_tariff: params.fetch(:seen_tariff, "none"))
    when :tariff_changed
      rate = @booking.tariff_rate
      now = rate ? "is now #{SystemCharge.tariff_text(rate)}" : "has ended"
      @booking.errors.add(:base, "The tariff to #{@booking.destination} #{now}. Check the total, then book the job")
      render :show, status: :unprocessable_entity
    when :booked then redirect_to job_path(@booking.job), notice: "Job #{@booking.job.reference} booked."
    when :closed then redirect_to jobs_path, alert: "That booking is already finished."
    else render :show, status: :unprocessable_entity
    end
  end
end
