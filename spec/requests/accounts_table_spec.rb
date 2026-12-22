require "rails_helper"

RSpec.describe "Filtering and sorting the customer tables" do
  def links(selector)
    Nokogiri::HTML(response.body).css(selector).to_h do |link|
      [link.text[/[A-Z]\w+( \w+)?/], Rack::Utils.parse_nested_query(URI(link["href"]).query)]
    end
  end

  def hidden_fields
    Nokogiri::HTML(response.body).css("form input[type=hidden]").to_h { |input| [input["name"], input["value"]] }
  end

  let!(:goats) { create(:customer, name: "Goats", contact_name: "Zed", industry: "Farming", home_system: "Vega") }
  let!(:hats) { create(:customer, name: "Hats", contact_name: "Amy", industry: "Clothing", home_system: "Altair") }
  let!(:spoons) { create(:customer, name: "Spoons", contact_name: "Moe", industry: "Homes", home_system: "Deneb") }

  describe "the customers list" do
    before do
      bill(hats, 900)
      bill(goats, 100)
      bill(goats, 200)
      bill(spoons, 5_000, paid_on: Date.current)
    end

    def bill(customer, amount, **)
      create(:invoice_line, amount:, invoice: create(:invoice, job: create(:job, :delivered, customer:), **))
    end

    def found(**params)
      get accounts_path(params)
      expect(response).to have_http_status(:ok)
      assigns(:accounts).map(&:name)
    end

    it "searches and filters", :aggregate_failures do
      expect(found).to eq(%w[Goats Hats Spoons])
      expect(found(q: { name_or_contact_name_or_item_names_cont: "hat" })).to eq(%w[Hats])
      expect(found(q: { name_or_contact_name_or_item_names_cont: "moe" })).to eq(%w[Spoons])
      expect(found(q: { industry_eq: "Farming" })).to eq(%w[Goats])
      expect(found(q: { home_system_eq: "Altair" })).to eq(%w[Hats])
      expect(found(q: { owing: "1" })).to eq(%w[Goats Hats])
      create(:item, account: spoons, name: "Force pikes")
      expect(found(q: { selling: "1" })).to eq(%w[Spoons])
      expect(found(q: { name_or_contact_name_or_item_names_cont: "pike" })).to eq(%w[Spoons])
      expect(found(q: { s: "items_count desc" }).first).to eq("Spoons")
      found(q: { owing: "1" })
      expect(response.body).to include(">Clear<")
      expect(found(q: { owing: "1", industry_eq: "Homes" })).to be_empty
      expect(response.body).to include("Show every account")
    end

    it "sorts by every heading, including the sums", :aggregate_failures do
      create(:job, customer: hats)
      create(:job, customer: hats)
      {
        name: %w[Goats Hats Spoons], industry: %w[Hats Goats Spoons], home_system: %w[Hats Spoons Goats],
        contact_name: %w[Hats Spoons Goats], jobs_count: %w[Spoons Goats Hats], owed: %w[Spoons Goats Hats]
      }.each do |column, order|
        expect(found(q: { s: "#{column} asc" })).to eq(order), column.to_s
        expect(found(q: { s: "#{column} desc" })).to eq(order.reverse), column.to_s
      end
      expect(links("thead a").values.map { |query| query["q"]["s"].split.first }).to eq(%w[name industry home_system contact_name items_count jobs_count owed])
    end

    it "keeps the filters when sorting, and ignores nonsense", :aggregate_failures do
      found(page: 1, q: { owing: "1", s: "owed desc" })
      expect(links("thead a")["Contact"]).to eq("q" => { "owing" => "1", "s" => "contact_name asc" })
      expect(hidden_fields).to eq("q[s]" => "owed desc")

      expect(found(q: "nonsense")).to eq(%w[Goats Hats Spoons])
      expect(found(q: { contact_email_cont: "x", s: "contact_email asc" }).size).to eq(3)
    end
  end

  describe "a customer's jobs" do
    before do
      create(:job, :delivered, customer: goats, reference: "LF-1", cargo: "Cheese", destination: "Polaris",
                               picked_up_at: 9.days.ago, promised_at: 6.days.ago, delivered_at: 5.days.ago)
      create(:job, customer: goats, reference: "LF-2", cargo: "Bells", destination: "Deneb")
      create(:job, customer: hats, reference: "LF-3", cargo: "Cheese")
    end

    def found(**query)
      get account_path(goats, q: query)
      assigns(:jobs).map(&:reference)
    end

    it "filters and sorts without leaving the customer", :aggregate_failures do
      expect(found).to eq(%w[LF-2 LF-1])
      expect(found(reference_or_cargo_or_pilot_name_cont: "cheese")).to eq(%w[LF-1])
      expect(found(status_eq: Job.statuses["scheduled"])).to eq(%w[LF-2])
      expect(found(status_eq: Job.statuses["delivered"])).to eq(%w[LF-1])
      expect(found(destination_eq: "Deneb")).to eq(%w[LF-2])
      expect(found(late: "1")).to eq(%w[LF-1])
      expect(found(s: "cargo asc")).to eq(%w[LF-2 LF-1])
      expect(found(s: "cargo desc")).to eq(%w[LF-1 LF-2])
      expect(Nokogiri::HTML(response.body).css("thead a").pluck("href")).to all(start_with("/accounts/#{goats.id}?"))
      expect(found(destination_eq: "Vega")).to be_empty
      expect(response.body).to include("No jobs match these filters.")
    end
  end

  describe "a customer's invoices" do
    before do
      invoice("INV-1", "LF-3", 500, issued_on: 60.days.ago, due_on: 1.day.ago)
      invoice("INV-2", "LF-2", 900, issued_on: 20.days.ago, due_on: Date.current)
      invoice("INV-3", "LF-1", 100, issued_on: 40.days.ago, due_on: 10.days.ago, paid_on: 12.days.ago)
      create(:invoice, number: "INV-9")
    end

    def invoice(number, reference, amount, **)
      create(:invoice_line, amount:, invoice: create(:invoice, number:, job: create(:job, :delivered, customer: goats, reference:), **))
    end

    def found(**query)
      get account_path(goats, tab: "invoices", q: query)
      assigns(:invoices).map(&:number)
    end

    it "filters by words, status and dates", :aggregate_failures do
      expect(found).to eq(%w[INV-2 INV-3 INV-1])
      expect(found(number_or_job_reference_cont: "LF-1")).to eq(%w[INV-3])
      expect(found(number_or_job_reference_cont: "INV-1")).to eq(%w[INV-1])
      expect(found(issued_on_gteq: 40.days.ago.to_date, issued_on_lteq: 40.days.ago.to_date)).to eq(%w[INV-3])
      expect(found(status_eq: "nonsense")).to be_empty
    end

    it "agrees with the status shown on each invoice", :aggregate_failures do
      expect(found(status_eq: "paid")).to eq(%w[INV-3])
      expect(assigns(:invoices)).to all(be_paid)
      expect(found(status_eq: "overdue")).to eq(%w[INV-1])
      expect(assigns(:invoices)).to all(be_overdue)
      expect(found(status_eq: "unpaid")).to eq(%w[INV-2])
    end

    it "sorts by every heading and stays on the tab", :aggregate_failures do
      {
        number: %w[INV-1 INV-2 INV-3], job_reference: %w[INV-3 INV-2 INV-1], issued_on: %w[INV-1 INV-3 INV-2],
        due_on: %w[INV-3 INV-1 INV-2], status: %w[INV-1 INV-3 INV-2], total: %w[INV-3 INV-1 INV-2]
      }.each do |column, order|
        expect(found(s: "#{column} asc")).to eq(order), column.to_s
      end
      expect(links("thead a").values.map { |query| query.values_at("tab", "q").then { |tab, q| [tab, q["s"].split.first] } })
        .to eq(%w[number job_reference issued_on due_on status total].map { |column| ["invoices", column] })
      expect(hidden_fields).to eq("tab" => "invoices", "q[s]" => "total asc")
    end
  end
end
