class BookingsController < ApplicationController
  before_action :set_booking, except: :create

  # Uses an empty booking again if there is one, so looking at the page doesn't leave empty ones behind.
  def create
    booking = Booking.open.find_by(Booking::FIELDS.index_with(nil)) || Booking.create!
    redirect_to booking_path(booking)
  end

  def show; end

  def update
    @booking.assign_attributes(params.require(:booking).permit(*Booking::FIELDS))
    suggested = fill_in_price
    return book(suggested) if params[:book]
    return redirect_to booking_path(@booking), notice: "Booking saved." if @booking.save

    render :show, status: :unprocessable_entity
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

  # True if the price was blank and now has the suggestion in it.
  def fill_in_price
    return false if @booking.quoted_price_before_type_cast.present?

    @booking.quoted_price = @booking.suggested_price&.amount
    @booking.quoted_price.present?
  end

  # Never books at a price the manager hasn't seen.
  def book(suggested)
    if suggested
      @booking.valid?(:book)
      @booking.errors.add(:quoted_price, "was blank, so the suggested price has been filled in. Check it, then book the job")
      return render :show, status: :unprocessable_entity
    end

    case @booking.book
    when :booked then redirect_to job_path(@booking.job), notice: "Job #{@booking.job.reference} booked."
    when :closed then redirect_to jobs_path, alert: "That booking is already finished."
    else render :show, status: :unprocessable_entity
    end
  end
end
