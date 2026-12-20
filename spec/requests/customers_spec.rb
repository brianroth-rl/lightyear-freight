require "rails_helper"

RSpec.describe "Customers" do
  let(:customer) { create(:customer, name: "Space Goat Dairy") }

  it "lists customers with what they owe, leaving out paid invoices" do
    unpaid = create(:invoice, job: create(:job, :delivered, customer:))
    paid = create(:invoice, job: create(:job, :delivered, customer:), paid_on: Date.current)
    create(:invoice_line, invoice: unpaid, amount: 1_500)
    create(:invoice_line, invoice: unpaid, charge_type: :storage, amount: 75)
    create(:invoice_line, invoice: paid, amount: 9_999)

    get customers_path

    expect(response.body).to include("Space Goat Dairy", "1,575 cr")
    expect(response.body).not_to include("11,574 cr")
  end

  it "shows 10 customers to a page" do
    create_list(:customer, 11)

    get customers_path
    expect(assigns(:customers).size).to eq(10)

    get customers_path(page: 2)
    expect(assigns(:customers).size).to eq(1)
  end

  it "shows only that customer's jobs and invoices" do
    create(:invoice, job: create(:job, :delivered, customer:, cargo: "Goat cheese"), number: "INV-GOAT")
    create(:job, cargo: "Somebody else's spoons")

    get customer_path(customer)

    expect(response.body).to include("Goat cheese", "INV-GOAT")
    expect(response.body).not_to include("Somebody else")
  end

  it "pages a customer's jobs and invoices separately, newest first", :aggregate_failures do
    customer = create(:customer)
    # Created newest first, so the order has to come from the dates.
    12.times do |i|
      job = create(:job, :delivered, customer:, reference: "LF-70#{format('%02d', i)}", promised_at: (i + 1).days.ago)
      create(:invoice, job:, number: "INV-70#{format('%02d', i)}", issued_on: (i + 1).days.ago)
    end

    get customer_path(customer, jobs_page: 2)

    expect(assigns(:jobs).map(&:reference)).to eq(%w[LF-7010 LF-7011])
    expect(response.body).to include("LF-7010", "INV-7000", "invoices_page=2")
    expect(response.body).not_to include("INV-7010")
  end
end
