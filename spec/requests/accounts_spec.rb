require "rails_helper"

RSpec.describe "Accounts" do
  let(:customer) { create(:customer, name: "Space Goat Dairy") }

  it "lists customers with what they owe, leaving out paid invoices" do
    unpaid = create(:invoice, job: create(:job, :delivered, customer:))
    paid = create(:invoice, job: create(:job, :delivered, customer:), paid_on: Date.current)
    create(:invoice_line, invoice: unpaid, amount: 1_500)
    create(:invoice_line, invoice: unpaid, charge_type: :storage, amount: 75)
    create(:invoice_line, invoice: paid, amount: 9_999)

    get accounts_path

    expect(response.body).to include("Space Goat Dairy", money("1,575"))
    expect(response.body).not_to include(money("11,574"))
  end

  it "shows 10 customers to a page" do
    create_list(:customer, 11)

    get accounts_path
    expect(assigns(:accounts).size).to eq(10)

    get accounts_path(page: 2)
    expect(assigns(:accounts).size).to eq(1)
  end

  it "shows only that customer's jobs and invoices, on separate tabs", :aggregate_failures do
    create(:invoice, job: create(:job, :delivered, customer:, cargo: "Goat cheese"), number: "INV-GOAT")
    create(:invoice, job: create(:job, :delivered, cargo: "Somebody else's spoons"), number: "INV-ELSE")

    [account_path(customer), account_path(customer, tab: "nonsense")].each do |path|
      get path
      expect(response.body).to include("Goat cheese")
      expect(response.body).not_to include("INV-GOAT", "Somebody else")
    end

    get account_path(customer, tab: "invoices")
    expect(response.body).to include("INV-GOAT")
    expect(response.body).not_to include("Goat cheese", "INV-ELSE")
  end

  it "pages each tab, newest first", :aggregate_failures do
    # Created newest first, so the order has to come from the dates.
    12.times do |i|
      job = create(:job, :delivered, customer:, reference: "LF-70#{format('%02d', i)}", promised_at: (i + 1).days.ago)
      create(:invoice, job:, number: "INV-70#{format('%02d', i)}", issued_on: (i + 1).days.ago)
    end

    get account_path(customer, page: 2)
    expect(assigns(:jobs).map(&:reference)).to eq(%w[LF-7010 LF-7011])

    get account_path(customer, tab: "invoices")
    expect(assigns(:invoices).first.number).to eq("INV-7000")
    expect(response.body).to match(/href="[^"]*page=2[^"]*tab=invoices/)
  end

  it "shows a seller's items first, next to what they buy", :aggregate_failures do
    create(:item, account: customer, name: "Force pikes")
    create(:job, customer:, cargo: "Goat cheese")
    get account_path(customer)
    page = Nokogiri::HTML(response.body)
    expect(page.css("nav[aria-label='Account details'] a").map(&:text)).to eq(%w[Items Sales Purchases Invoices])
    expect(page.css("tbody td").map(&:text)).to eq(["Force pikes", "Not known"])
    expect(page.at_css("[aria-label=Summary]").text).to include("Seller")

    get account_path(customer, tab: "purchases")
    expect(response.body).to include("Goat cheese")
    get account_path(create(:account), tab: "items")
    expect(Nokogiri::HTML(response.body).css("nav[aria-label='Account details'] a").map(&:text)).to eq(%w[Purchases Invoices])
    expect(Nokogiri::HTML(response.body).at_css("[aria-label=Summary]").text).not_to include("Seller", "Wookieepedia")
  end

  describe "the summary" do
    it "adds up the customer's jobs and money", :aggregate_failures do
      late = create(:job, :delivered, customer:, picked_up_at: 9.days.ago, promised_at: 5.days.ago, delivered_at: 4.days.ago)
      on_time = create(:job, :delivered, customer:, picked_up_at: 9.days.ago, promised_at: 3.days.ago, delivered_at: 4.days.ago)
      paid = create(:job, :delivered, customer:, picked_up_at: 9.days.ago, promised_at: 3.days.ago, delivered_at: 4.days.ago)
      create(:invoice_line, invoice: create(:invoice, job: late, issued_on: 9.days.ago, due_on: 1.day.ago), amount: 1_000)
      create(:invoice_line, invoice: create(:invoice, job: on_time, due_on: Date.current), amount: 200)
      create(:invoice_line, invoice: create(:invoice, job: paid, paid_on: Date.current), amount: 30)
      create(:invoice_line, amount: 5_000)

      expect(customer).to have_attributes(amount_billed: 1_230, amount_owed: 1_200, amount_overdue: 1_000, on_time_percent: 67)
      get account_path(customer)
      expect(response.body).to include(money("1,230"), money("1,200"), "#{money('1,000')} past due", "67%")
    end

    it "shows the customer's details and a robot that isn't told who they are", :aggregate_failures do
      customer.update!(industry: "Animals and farming", about: "Keeps <b>goats</b>.", contact_role: "Farm Manager", phone: "555-0134",
                       address: "Long Barn", employees: 42, account_since: Date.new(2018, 3, 1))
      get account_path(customer)

      expect(response.body).to include("Animals and farming", "Keeps &lt;b&gt;goats", "Farm Manager", "555-0134", "Long Barn", "42 employees", "March 2018")
      expect(Nokogiri::HTML(response.body).at_css("img")["src"]).to eq("https://robohash.dark-gaming.com/customer-#{customer.id}?size=240x240")
    end

    it "shows a logo in place of the robot, with a link to the wiki", :aggregate_failures do
      customer.update!(logo_url: "https://example.com/logo.png", wiki_url: "https://example.com/wiki")
      get account_path(customer)
      image = Nokogiri::HTML(response.body).at_css("img")
      expect(image.to_h).to include("src" => "https://example.com/logo.png", "alt" => "Logo of Space Goat Dairy", "referrerpolicy" => "no-referrer")
      expect(response.body).to include('href="https://example.com/wiki"')
    end

    it "copes with a customer who has no details or jobs yet", :aggregate_failures do
      get account_path(customer)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("None yet", "No purchases yet.")
      expect(response.body).not_to include("Account since")
    end
  end
end
