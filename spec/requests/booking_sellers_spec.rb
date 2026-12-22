require "rails_helper"

RSpec.describe "Sellers on bookings and jobs" do
  let(:arms) { create(:account, name: "Arms", home_system: "Naboo", items: [Item.new(name: "Pikes"), Item.new(name: "Shields")]) }
  let(:boots) { create(:account, name: "Boots", home_system: "Scarif", items: [Item.new(name: "Shields")]) }
  let(:base) { create(:account, name: "Echo Base", home_system: "Kessel") }
  let(:booking) { Booking.create! }

  before { %w[Naboo Scarif Kessel Hoth].each { |name| create(:destination, name:) } }

  def page = Nokogiri::HTML(response.body)

  def change(**fields)
    patch booking_path(booking), params: { booking: fields }, as: :turbo_stream
    booking.reload
  end

  it "fills in where the job starts and ends, and keeps what was chosen", :aggregate_failures do
    change(seller_id: arms.id)
    expect(response.body).to include('target="field_cargo"', "Pikes", 'target="field_origin"', 'target="booking_trip"')
    change(customer_id: base.id)
    expect(booking).to have_attributes(origin: "Naboo", destination: "Kessel", hand_set: %w[seller_id customer_id])

    change(seller_id: boots.id)
    expect(booking.origin).to eq("Scarif")
    change(origin: "Hoth")
    change(seller_id: arms.id)
    expect(booking.origin).to eq("Hoth")
  end

  it "clears an item the new seller doesn't have, and keeps one they do", :aggregate_failures do
    change(seller_id: arms.id)
    change(cargo: "Shields")
    change(seller_id: boots.id)
    expect(booking.cargo).to eq("Shields")
    change(seller_id: arms.id)
    change(cargo: "Pikes")
    change(seller_id: boots.id)
    expect(booking).to have_attributes(cargo: nil, hand_set: ["seller_id"])
    change(cargo: "Pikes")
    expect(response.body).to include("isn&#39;t on Boots&#39;s list")
    expect(booking.cargo).to be_nil
  end

  it "leaves one end empty when both are in the same system", :aggregate_failures do
    base.update!(home_system: "Naboo")
    change(seller_id: arms.id)
    change(customer_id: base.id)
    expect(response.body).to include("both in Naboo, so one end has to be somewhere else")
    expect(booking).to have_attributes(origin: "Naboo", destination: nil)
    change(seller_id: boots.id)
    expect(booking).to have_attributes(origin: "Scarif", destination: "Naboo")

    change(seller_id: "", customer_id: base.id)
    change(seller_id: arms.id)
    expect(booking).to have_attributes(origin: nil, destination: "Naboo")
    change(customer_id: create(:account, home_system: "Kessel").id)
    expect(booking).to have_attributes(origin: "Naboo", destination: "Kessel")
  end

  it "refuses one account on both sides, and offers only sellers", :aggregate_failures do
    change(seller_id: arms.id)
    change(customer_id: arms.id)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Seller can&#39;t also be the customer")
    base
    get booking_path(booking)
    expect(page.css("#booking_seller_id option").map(&:text)).to eq(["Choose a seller", "Arms"])
    expect(page.css("#booking_cargo option").map(&:text)).to eq(["Choose an item", "Pikes", "Shields"])
    expect(build(:job, customer: arms, seller: arms)).not_to be_valid
  end

  it "won't book without a seller, or with an item that has left the list", :aggregate_failures do
    ready = create(:booking, seller: arms, cargo: "Pikes", origin: "Naboo", destination: "Kessel")
    expect(ready).to be_valid(:book)
    ready.update!(seller: nil)
    expect(ready.book).to eq(:invalid)
    expect(ready.errors.full_messages).to include("Seller can't be blank")
    ready.update!(seller: arms, cargo: "Pikes")
    arms.items.find_by!(name: "Pikes").destroy!
    expect(Booking.find(ready.id).book).to eq(:invalid)
  end

  it "names the seller on the job, its invoice and the tables, and keeps the item's name", :aggregate_failures do
    ready = create(:booking, seller: arms, cargo: "Pikes", origin: "Naboo", destination: "Kessel")
    expect(ready.book).to eq(:booked)
    job = ready.job
    arms.items.find_by!(name: "Pikes").update!(name: "Force pikes")
    expect(job.reload).to have_attributes(seller: arms, cargo: "Pikes")
    create(:job, reference: "LF-1")

    [job_path(job), jobs_path, invoice_path(create(:invoice, job:)), account_path(job.customer), pilot_path(job.pilot, tab: "jobs")].each do |path|
      get path
      expect(page.css("a[href='#{account_path(arms)}']").map(&:text)).to eq(["Arms"]), path
    end

    get jobs_path(q: { seller_id_eq: arms.id })
    expect(assigns(:jobs)).to eq([job])
    get account_path(arms, tab: "sales", q: { reference_or_cargo_or_customer_name_or_pilot_name_cont: "pike" })
    expect(assigns(:jobs)).to eq([job])
    expect(page.css("main a[href='#{account_path(job.customer)}']").size).to eq(1)
    get account_path(boots, tab: "sales")
    expect(page.text).to include("No sales yet.")
  end
end
