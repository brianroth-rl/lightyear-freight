require "rails_helper"

RSpec.describe "Bookings" do
  let(:booking) { create(:booking) }

  before { create(:job, reference: "LF-1185", promised_at: 1.month.ago, quoted_price: 1_600, mass_tonnes: 400) }

  def page = Nokogiri::HTML(response.body)

  def submit(to: booking, book: false, **fields)
    patch booking_path(to), params: { booking: fields, **(book ? { book: "1" } : {}) }
  end

  it "starts an empty booking, and doesn't pile them up", :aggregate_failures do
    2.times { post bookings_path }
    expect(response).to redirect_to(booking_path(Booking.sole))
    get booking_path(Booking.sole)
    expect(response.body).to include("The suggested price appears here")
    get jobs_path
    expect(response.body).to include("Book a job")
    expect(response.body).not_to include("Unfinished bookings")
  end

  it "saves a half finished booking, suggests the price and lists it to continue or discard", :aggregate_failures do
    post bookings_path
    started = Booking.sole
    submit(to: started, cargo: " Beige  socks ", mass_tonnes: "40", origin: "", quoted_price: "")
    expect(response).to redirect_to(booking_path(started))
    expect(started.reload).to have_attributes(cargo: "Beige socks", origin: nil, quoted_price: 1_600, status: "open")
    follow_redirect!
    expect(page.at_css("form.space-y-4").text.squish).to include("Suggested: 1,600 credits. The 1 past job closest in weight")

    get jobs_path
    expect(response.body).to include("Unfinished bookings", "Beige socks for a customer to be decided, ? → ?")
    delete booking_path(started)
    expect(started.reload).to be_discarded
    get booking_path(started)
    expect(flash[:alert]).to include("already discarded")
  end

  it "books the job once, with the next number", :aggregate_failures do
    expect { submit(book: true, cargo: "Argyle socks", quoted_price: "1700") }.to change(Job, :count).by(1)
    job = Job.find_by!(reference: "LF-1186")
    expect(response).to redirect_to(job_path(job))
    expect(job).to have_attributes(
      status: "scheduled", customer: booking.customer, pilot: booking.pilot, cargo: "Argyle socks", mass_tonnes: 40,
      origin: "Vega", destination: "Sirius B", promised_at: booking.promised_at, quoted_price: 1_700
    )
    expect(booking.reload).to have_attributes(status: "booked", job:)

    expect { submit(book: true, cargo: "Again") }.not_to change(Job, :count)
    expect(response).to redirect_to(job_path(job))
  end

  it "won't book twice from two open pages", :aggregate_failures do
    first, second = Array.new(2) { Booking.find(booking.id) }
    expect([first.book, second.book]).to eq(%i[booked closed])
    expect(Job.where(reference: "LF-1187")).to be_empty
  end

  it "says everything that is missing, and books nothing", :aggregate_failures do
    post bookings_path
    expect { submit(to: Booking.sole, book: true, cargo: "Socks") }.not_to change(Job, :count)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(page.css("[role=alert] li").map(&:text)).to contain_exactly(
      "Customer can't be blank", "Pilot can't be blank", "Weight can't be blank", "Origin can't be blank",
      "Destination can't be blank", "Promised time can't be blank", "Price can't be blank"
    )
    expect(page.at_css("#booking_cargo")["value"]).to eq("Socks")
  end

  it "never books at a price that wasn't shown first", :aggregate_failures do
    expect { submit(book: true, quoted_price: "") }.not_to change(Job, :count)
    expect(page.at_css("[role=alert]").text).to include("filled in with the suggested price")
    expect(page.at_css("#booking_quoted_price")["value"]).to eq("1600")
  end

  it "keeps the suggested price in step with the weight until a price is set by hand", :aggregate_failures do
    create(:job, promised_at: 1.month.ago, quoted_price: 900, mass_tonnes: 5)
    stub_const("SuggestedPrice::JOBS", 1)
    submit(quoted_price: "", mass_tonnes: "390")
    expect(booking.reload.quoted_price).to eq(1_600)
    expect { submit(book: true, mass_tonnes: "5") }.not_to change(Job, :count)
    expect(page.at_css("#booking_quoted_price")["value"]).to eq("900")

    submit(quoted_price: "1234")
    submit(mass_tonnes: "5")
    expect(booking.reload).to have_attributes(quoted_price: 1_234, hand_set: contain_exactly("quoted_price", "mass_tonnes"))
  end

  describe "saving one field as it is changed" do
    def autosave(**fields)
      patch booking_path(booking), params: { booking: fields }, as: :turbo_stream
      Nokogiri::HTML5.fragment(response.body).css("turbo-stream").pluck("target")
    end

    it "saves it and sends back only what it affects", :aggregate_failures do
      expect(autosave(mass_tonnes: "41")).to eq(%w[booking_errors field_mass_tonnes field_quoted_price field_pilot_id])
      expect(autosave(cargo: "Odd socks")).to eq(%w[booking_errors field_cargo])
      expect(booking.reload).to have_attributes(mass_tonnes: 41, cargo: "Odd socks", hand_set: %w[mass_tonnes cargo])
      autosave(cargo: "")
      expect(booking.reload).to have_attributes(cargo: nil, hand_set: %w[mass_tonnes])
    end

    it "explains a problem and saves nothing", :aggregate_failures do
      expect(autosave(promised_at: 1.day.ago.to_s)).to eq(%w[booking_errors])
      expect(response.body).to include("Promised time has to be in the future")
      expect(booking.reload.hand_set).to be_empty
    end
  end

  it "refuses details that make no sense, even when saving for later", :aggregate_failures do
    grounded = create(:pilot, status: :grounded)
    {
      { mass_tonnes: "0" } => "Weight must be greater than 0", { mass_tonnes: "1.5" } => "Weight must be an integer",
      { mass_tonnes: "lots" } => "Weight is not a number", { quoted_price: "99999999999" } => "Price must be less than",
      { origin: "Earth" } => "Origin isn't a system we serve", { destination: "Vega" } => "Destination has to be different",
      { promised_at: 1.day.ago.to_s } => "Promised time has to be in the future", { pilot_id: grounded.id } => "Pilot is grounded",
      { customer_id: "0" } => "Customer can't be blank"
    }.each do |wrong, message|
      submit(**wrong)
      expect(response).to have_http_status(:unprocessable_entity), wrong.inspect
      expect(page.at_css("[role=alert]").text).to include(message)
    end
    expect(booking.reload.updated_at).to eq(booking.created_at)
  end

  it "checks again when booking, because time passes and pilots change", :aggregate_failures do
    booking.pilot.on_leave!
    travel_to(booking.promised_at + 1.hour) do
      submit(cargo: "Still socks")
      expect(response).to redirect_to(booking_path(booking))
      submit(book: true, cargo: "Still socks")
      expect(page.at_css("[role=alert]").text).to include("Pilot is on leave", "Promised time has to be in the future")
    end
  end

  it "warns about a record weight and a customer who costs us money, but allows both", :aggregate_failures do
    figures = instance_double(Pricing::Figures, flagged?: true)
    allow(Pricing::Report).to receive(:new).and_return(instance_double(Pricing::Report, customer: [figures, figures]))
    submit(mass_tonnes: "401")
    follow_redirect!
    expect(response.body).to include("heavier than anything we", "The record is 400 metric tons", "costs us more than their price covers")
  end
end
