require "rails_helper"

RSpec.describe "Destinations" do
  let!(:kessel) { create(:destination, name: "Kessel", known_for: "Spice mining") }
  let!(:naboo) { create(:destination, name: "Naboo", region: "Mid Rim", known_for: "Plasma and art") }
  let!(:mantell) { create(:destination, name: "Ord Mantell", region: "Mid Rim", known_for: "Salvage") }

  def deliver(destination, late: false, **)
    create(:job, :delivered, destination: destination.name, picked_up_at: 9.days.ago, delivered_at: 5.days.ago, promised_at: late ? 6.days.ago : 4.days.ago, **)
  end

  def found(**params)
    get destinations_path(params)
    expect(response).to have_http_status(:ok)
    assigns(:destinations).map(&:name)
  end

  def row(name)
    Nokogiri::HTML(response.body).css("tbody tr").find { |tr| tr.text.include?(name) }.css("td").map { |td| td.text.strip }
  end

  it "shows the work at each destination", :aggregate_failures do
    2.times { deliver(kessel, mass_tonnes: 600) }
    deliver(kessel, late: true, mass_tonnes: 5)
    create(:job, destination: "Kessel")
    create(:job, :in_transit, destination: "Kessel")
    create(:job, origin: "Naboo", destination: "Kessel", status: :cancelled)
    found

    expect(row("Kessel")).to eq(["Kessel", "Outer Rim", "Spice mining", "None", "None", "None", "6", "2", "1,205", "66.7%"])
    expect(row("Naboo")).to eq(["Naboo", "Mid Rim", "Plasma and art", "None", "None", "None", "0", "0", "0", "None yet"])
  end

  it "opens a place with a hyphen in its name, and lets it be booked before any job has been there", :aggregate_failures do
    create(:destination, name: "Ahch-To")
    create(:destination, name: "Yavin 4")
    ["/destinations/ahch-to", "/destinations/yavin-4", "/destinations/ord-mantell"].each do |path|
      get path
      expect(response).to have_http_status(:ok), path
    end
    expect(Job.systems).to eq(["Ahch-To", "Kessel", "Naboo", "Ord Mantell", "Yavin 4"])
    expect(build(:booking, origin: "Ahch-To", destination: "Yavin 4")).to be_valid
  end

  it "searches and filters", :aggregate_failures do
    create(:job, :in_transit, destination: "Ord Mantell")
    deliver(naboo)

    expect(found).to eq(["Kessel", "Naboo", "Ord Mantell"])
    expect(found(q: { name_or_known_for_cont: "mantell" })).to eq(["Ord Mantell"])
    expect(found(q: { name_or_known_for_cont: "spice" })).to eq(["Kessel"])
    expect(found(q: { region_eq: "Mid Rim" })).to eq(["Naboo", "Ord Mantell"])
    expect(found(q: { in_progress: "1" })).to eq(["Ord Mantell"])
    create(:system_charge, destination: naboo, amount: 0)
    create(:system_charge, destination: kessel, amount: 3, starts_on: Date.tomorrow)
    create(:system_charge, destination: mantell, amount: 7.25)
    expect(found(q: { with_charges: "1" })).to eq(["Ord Mantell"])
    expect(row("Ord Mantell")).to include("7.25 credits")
    expect(found(q: { in_progress: "1" })).to eq(["Ord Mantell"])
    expect(response.body).to include(">Clear<")
    expect(found(q: { in_progress: "1", region_eq: "Outer Rim" })).to be_empty
    expect(response.body).to include("Show every system")
  end

  it "sorts by every heading, both ways", :aggregate_failures do
    kessel.update!(region: "Core Worlds")
    naboo.update!(region: "Outer Rim")
    deliver(naboo, mass_tonnes: 900)
    2.times { deliver(mantell, late: true, mass_tonnes: 1) }
    deliver(mantell, mass_tonnes: 1)
    4.times { deliver(kessel, late: true, mass_tonnes: 10) }
    create(:job, destination: "Kessel")
    2.times { create(:job, :in_transit, destination: "Naboo") }
    create(:job, destination: "Ord Mantell", status: :cancelled)

    create(:system_charge, destination: kessel, amount: 10)
    create(:system_charge, destination: mantell, amount: 9.5)
    create(:system_charge, destination: kessel, kind: :docking_fee, amount: 80)
    create(:system_charge, destination: naboo, kind: :docking_fee, amount: 90)
    create(:system_charge, destination: mantell, kind: :transit_fee, amount: 20)
    create(:system_charge, destination: naboo, kind: :transit_fee, amount: 30)

    { name: %w[Kessel Naboo Ord], tariff: %w[Naboo Ord Kessel], docking_fee: %w[Ord Kessel Naboo], transit_fee: %w[Kessel Ord Naboo], region: %w[Kessel Ord Naboo], known_for: %w[Naboo Ord Kessel], jobs_count: %w[Naboo Ord Kessel],
      in_progress_count: %w[Ord Kessel Naboo], tons_delivered: %w[Ord Kessel Naboo], on_time: %w[Kessel Ord Naboo] }.each do |column, order|
      expect(found(q: { s: "#{column} asc" }).map { |name| name.split.first }).to eq(order), column.to_s
      expect(found(q: { s: "#{column} desc" }).map { |name| name.split.first }).to eq(order.reverse), column.to_s
    end
    sorts = Nokogiri::HTML(response.body).css("thead a").map { |link| link["href"][/s%5D=(\w+)/, 1] }
    expect(sorts).to eq(%w[name region known_for tariff docking_fee transit_fee jobs_count in_progress_count tons_delivered on_time])
  end

  it "shows 10 to a page, and ignores nonsense in the address", :aggregate_failures do
    create_list(:destination, 11)

    expect(found(q: "nonsense").size).to eq(10)
    expect(found(page: 2).size).to eq(4)
    expect(found(q: { s: "created_at asc", id_eq: kessel.id }).size).to eq(10)
  end

  describe "a destination's page" do
    def jobs_found(**query)
      get destination_path(mantell, q: query)
      expect(response).to have_http_status(:ok)
      assigns(:jobs).map(&:reference)
    end

    it "shows the summary", :aggregate_failures do
      mantell.update!(terrain: "Scrapyards", port: "Ord Mantell City", about: "Buy <b>back</b> the part.")
      job = deliver(mantell, mass_tonnes: 1_200)
      deliver(mantell, late: true, mass_tonnes: 1)
      create(:job, destination: "Ord Mantell")
      create(:invoice_line, invoice: create(:invoice, job:), amount: 2_345)
      create(:invoice_line, amount: 9_999)
      create(:customer, home_system: "Ord Mantell")
      get "/destinations/ord-mantell"

      text = Nokogiri::HTML(response.body).at_css("[aria-label=Summary]").text.squish
      expect(text).to include("Ord Mantell Mid Rim", "Buy <b>back</b> the part.", "Jobs 3", "In progress 1", "Delivered on time 50%", "Metric tons delivered 1,201", "2,345")
      expect(text).to include("Known for Salvage", "Terrain Scrapyards", "Main port Ord Mantell City", "Accounts based here 1")
    end

    it "shows the pictures and planet facts, without telling the wiki which page they are on", :aggregate_failures do
      mantell.update!(picture_url: "https://example.com/globe.png", scenery_url: "https://example.com/view.png", wiki_url: "https://example.com/wiki",
                      climate: "Temperate", natives: "Savrip", sector: "Bright Jewel", grid_square: "L-7", day_hours: 26, diameter_km: 14_050, suns: 1, moons: 0)
      get destination_path(mantell)

      panel = Nokogiri::HTML(response.body).at_css("[aria-label=Summary]")
      expect(panel.css("img").map { |image| image.to_h.values_at("src", "alt", "referrerpolicy") }).to eq(
        [["https://example.com/view.png", "Scenery on Ord Mantell", "no-referrer"], ["https://example.com/globe.png", "Ord Mantell from space", "no-referrer"]]
      )
      expect(panel.at_css("a[href='https://example.com/wiki']")["rel"]).to eq("noreferrer")
      expect(panel.text.squish).to include("Climate Temperate", "Native species Savrip", "Sector Bright Jewel", "Galactic grid L-7", "26 hours", "14,050 km", "1 sun, no moons")
      expect(panel.text).not_to include("Population")
      mantell.update!(day_hours: 1_272, suns: nil)
      get destination_path(mantell)
      expect(response.body).to include("53 standard days", "No moons")
    end

    it "shows who and where most deliveries come from, with links", :aggregate_failures do
      regular = create(:customer, name: "Regular & Co")
      often = create(:pilot, name: "Often Here")
      2.times { create(:job, :delivered, destination: "Ord Mantell", origin: "Kessel", customer: regular, pilot: often) }
      create(:job, :delivered, destination: "Ord Mantell", delivered_at: 1.minute.ago, reference: "LF-77")
      3.times { create(:job, destination: "Ord Mantell") }
      get destination_path(mantell)

      panel = Nokogiri::HTML(response.body).at_css("[aria-label=Summary]")
      expect(panel.text.squish).to include("Regular & Co, 2 jobs", "Often Here, 2 jobs", "Kessel, 2 jobs", "Last delivery LF-77, ")
      expect(panel.css("a").pluck("href")).to include("/accounts/#{regular.id}", "/pilots/#{often.id}", "/destinations/kessel", "/jobs/LF-77")
    end

    it "lists only the jobs delivering there, with filters and sorting", :aggregate_failures do
      create(:job, destination: "Ord Mantell", reference: "LF-1", cargo: "Cheese", promised_at: 1.day.ago)
      create(:job, :in_transit, destination: "Ord Mantell", reference: "LF-2", cargo: "Bells")
      create(:job, origin: "Ord Mantell", destination: "Kessel", reference: "LF-3")

      expect(jobs_found).to eq(%w[LF-2 LF-1])
      expect(jobs_found(reference_or_cargo_or_customer_name_or_pilot_name_cont: "bell")).to eq(%w[LF-2])
      expect(jobs_found(status_eq: Job.statuses["in_transit"])).to eq(%w[LF-2])
      expect(jobs_found(late: "1")).to eq(%w[LF-1])
      expect(jobs_found(s: "cargo desc")).to eq(%w[LF-1 LF-2])
      page = Nokogiri::HTML(response.body)
      expect(page.css("thead a").pluck("href")).to all(start_with("/destinations/ord-mantell?"))
      expect(page.at_css("select[name='q[destination_eq]']")).to be_nil
      expect(page.at_css("select[name='q[pilot_id_eq]']")).to be_present
    end

    it "has a tab for each section, and starts with the jobs", :aggregate_failures do
      { nil => "Jobs", "nonsense" => "Jobs", "nearest" => "Nearby systems", "charges" => "System charges" }.each do |tab, name|
        get destination_path(mantell, tab:)
        details = Nokogiri::HTML(response.body).at_css("#details")
        expect(details.css("nav a").map(&:text)).to eq(["Jobs", "Nearby systems", "System charges"])
        expect(details.css("nav a[aria-current=page]").map(&:text)).to eq([name])
        expect([details.text.include?("No jobs yet."), details.text.include?("No lanes lead here yet."), details.text.include?("No charges here.")])
          .to eq(["Jobs", "Nearby systems", "System charges"].map { |each| each == name })
      end
      expect(Nokogiri::HTML(response.body).css("#details nav a").pluck("href")).to include("/destinations/ord-mantell?tab=nearest#details")
    end

    it "copes with no jobs or details, and an unknown place", :aggregate_failures do
      get destination_path(kessel)
      expect(response.body).to include("No jobs yet.", "None yet")
      expect(response.body).not_to include("Terrain", "Main port", "Climate", "Wookieepedia", "from space", "Scenery on")
      get "/destinations/tatooine"
      expect(response).to have_http_status(:not_found)
    end
  end

  it "is linked from jobs and invoices, if it has a page", :aggregate_failures do
    job = create(:job, origin: "Naboo", destination: "Ord Mantell")
    invoice = create(:invoice, job:)
    [jobs_path, job_path(job), invoice_path(invoice)].each do |path|
      get path
      expect(Nokogiri::HTML(response.body).at_css("main a[href='/destinations/ord-mantell']")&.text).to eq("Ord Mantell"), path
    end
    create(:job, destination: "Vega")
    get jobs_path
    expect(response.body).to include("→ Vega")
  end
end
