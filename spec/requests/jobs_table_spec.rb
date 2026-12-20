require "rails_helper"

RSpec.describe "Filtering and sorting the jobs table" do
  let(:goats) { create(:customer, name: "Space Goat Dairy") }
  let(:spoons) { create(:customer, name: "Infinite Spoons") }
  let(:han) { create(:pilot, name: "Han Solo") }
  let(:rey) { create(:pilot, name: "Rey") }

  let!(:cheese) do
    create(:job, :delivered, reference: "LF-1", customer: goats, pilot: rey, cargo: "Cheese", destination: "Vega",
                             picked_up_at: Time.utc(2026, 5, 1), promised_at: Time.utc(2026, 5, 10, 18), delivered_at: Time.utc(2026, 5, 12))
  end
  let!(:ladles) do
    create(:job, :delivered, reference: "LF-2", customer: spoons, pilot: han, cargo: "Ladles", destination: "Polaris",
                             picked_up_at: Time.utc(2026, 5, 1), promised_at: Time.utc(2026, 5, 20, 18), delivered_at: Time.utc(2026, 5, 19))
  end
  let!(:bells) do
    create(:job, reference: "LF-3", customer: goats, pilot: han, cargo: "Bells", destination: "Vega", promised_at: 1.week.from_now)
  end

  def found(**params)
    get jobs_path(params)
    expect(response).to have_http_status(:ok)
    assigns(:jobs).map(&:reference)
  end

  it "starts with the newest, and marks that heading as sorted", :aggregate_failures do
    expect(found).to eq(%w[LF-3 LF-2 LF-1])
    expect(response.body.scan(/aria-sort="(\w+)"/).flatten).to eq(["descending"])
  end

  it "searches the job, customer, cargo and pilot together", :aggregate_failures do
    search = ->(words) { found(q: { reference_or_cargo_or_customer_name_or_pilot_name_cont: words }) }

    expect(search.call("LF-2")).to eq(%w[LF-2])
    expect(search.call("goat")).to eq(%w[LF-3 LF-1])
    expect(search.call("ladle")).to eq(%w[LF-2])
    expect(search.call("solo")).to eq(%w[LF-3 LF-2])
    expect(search.call("100%")).to be_empty
    expect(response.body).to include("Show every job")
  end

  it "filters by destination, pilot and late", :aggregate_failures do
    expect(found(q: { destination_eq: "Vega" })).to eq(%w[LF-3 LF-1])
    expect(found(q: { pilot_id_eq: han.id })).to eq(%w[LF-3 LF-2])
    expect(found(q: { late: "1" })).to eq(%w[LF-1])
    expect(found(q: { destination_eq: "Vega", pilot_id_eq: han.id })).to eq(%w[LF-3])
  end

  it "includes the whole of the first and last day", :aggregate_failures do
    expect(found(q: { promised_at_gteq: "2026-05-10", promised_at_by: "2026-05-20" })).to eq(%w[LF-2 LF-1])
    expect(response.body).to include('value="2026-05-10"', 'value="2026-05-20"')
    expect(found(q: { promised_at_by: "2026-05-19" })).to eq(%w[LF-1])
  end

  it "sorts by every heading, both ways", :aggregate_failures do
    {
      reference: %w[LF-1 LF-2 LF-3], customer_name: %w[LF-2 LF-3 LF-1], cargo: %w[LF-3 LF-1 LF-2],
      destination: %w[LF-2 LF-3 LF-1], pilot_name: %w[LF-3 LF-2 LF-1], promised_at: %w[LF-1 LF-2 LF-3], status: %w[LF-3 LF-2 LF-1]
    }.each do |column, order|
      expect(found(q: { s: "#{column} asc" })).to eq(order), column.to_s
    end
    expect(found(q: { s: "cargo desc" })).to eq(%w[LF-2 LF-1 LF-3])

    cheese.update!(origin: "Sirius A", destination: "Vega")
    bells.update!(origin: "Sirius A", destination: "Deneb")
    ladles.update!(origin: "Altair")
    expect(found(q: { s: "route asc" })).to eq(%w[LF-2 LF-3 LF-1])
    expect(Nokogiri::HTML(response.body).css("thead a").map { |link| link["href"][/s%5D=(\w+)/, 1] })
      .to eq(%w[reference customer_name cargo route pilot_name promised_at status])
  end

  it "keeps the filters, status and sort when one of them changes", :aggregate_failures do
    expect(found(status: "delivered", page: 1, q: { destination_eq: "Vega", s: "cargo asc" })).to eq(%w[LF-1])

    page = Nokogiri::HTML(response.body)
    links = page.css("thead a, nav.tabs a").to_h { |link| [link.text[/[A-Z]\w+( \w+)?/], Rack::Utils.parse_nested_query(URI(link["href"]).query)] }
    expect(links["Pilot"]).to include("status" => "delivered", "q" => { "destination_eq" => "Vega", "s" => "pilot_name asc" })
    expect(links["Pilot"]).not_to include("page")
    expect(links["Scheduled"]).to eq("status" => "scheduled", "q" => { "destination_eq" => "Vega", "s" => "cargo asc" })
    form = page.at_css("form.job_search, form#job_search")
    expect(form.css("input[type=hidden]").to_h { |input| [input["name"], input["value"]] }).to eq("status" => "delivered", "q[s]" => "cargo asc")
  end

  it "offers to clear the filters only when there are some", :aggregate_failures do
    found(q: { s: "cargo asc", destination_eq: "" })
    expect(response.body).not_to include(">Clear<")

    [{ late: "1" }, { destination_eq: "Vega" }].each do |filter|
      found(q: filter)
      expect(response.body).to include(">Clear<")
    end
  end

  it "survives nonsense in the address", :aggregate_failures do
    everything = %w[LF-3 LF-2 LF-1]

    expect(found(q: "nonsense")).to eq(everything)
    expect(found(q: { s: "password asc" })).to match_array(everything)
    expect(found(q: { s: { a: 1 } })).to eq(everything)
    expect(found(q: { customer_contact_email_cont: "x" })).to eq(everything)
    expect(found(q: { promised_at_gteq: "banana", promised_at_by: "banana" })).to eq(everything)
    expect(found(q: { destination_eq: ["Vega"] })).to eq(everything)
    expect(found(page: "-1")).to eq(everything)
  end

  it "leaves the headings plain on a customer's page" do
    get customer_path(goats)

    expect(Nokogiri::HTML(response.body).css("thead a")).to be_empty
  end
end
