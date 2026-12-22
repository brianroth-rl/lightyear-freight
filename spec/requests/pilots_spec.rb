require "rails_helper"

RSpec.describe "Pilots" do
  let!(:han) { create(:pilot, name: "Han Solo", ship_name: "Falcon") }
  let!(:rey) { create(:pilot, name: "Rey", ship_name: "Ghost", status: :grounded) }
  let!(:finn) { create(:pilot, name: "Finn", ship_name: "Phantom", status: :on_leave) }

  def deliver(pilot, late: false)
    create(:job, :delivered, pilot:, picked_up_at: 9.days.ago, delivered_at: 5.days.ago, promised_at: late ? 6.days.ago : 4.days.ago)
  end

  def found(**params)
    get pilots_path(params)
    expect(response).to have_http_status(:ok)
    assigns(:pilots).map(&:name)
  end

  def row(name)
    Nokogiri::HTML(response.body).css("tbody tr").find { |tr| tr.text.include?(name) }
  end

  it "shows each pilot's work, with links to their jobs", :aggregate_failures do
    2.times { deliver(han) }
    late = deliver(han, late: true)
    flying = create(:job, :in_transit, pilot: han)
    found

    expect(row("Han Solo").css("td").map { |td| td.text.strip }).to eq(["Han Solo", "Falcon", "Active", "4", "1", "66.7%"])
    expect(row("Rey").css("td").map { |td| td.text.strip }).to eq(["Rey", "Ghost", "Grounded", "0", "0", "None yet"])

    links = row("Han Solo").css("a").pluck("href")
    expect(links.first).to eq(pilot_path(han))
    get links.first
    expect(assigns(:tab)).to eq("plan")
    get pilot_path(han, tab: "jobs")
    expect(assigns(:jobs)).to include(late, flying)
    get links.last
    expect(assigns(:jobs)).to eq([flying])
  end

  it "searches and filters", :aggregate_failures do
    create(:job, :in_transit, pilot: rey)

    expect(found).to eq(["Finn", "Han Solo", "Rey"])
    expect(found(q: { name_or_ship_name_cont: "solo" })).to eq(["Han Solo"])
    expect(found(q: { name_or_ship_name_cont: "phantom" })).to eq(%w[Finn])
    Pilot.statuses.each_value { |status| expect(found(q: { status_eq: status }).size).to eq(1) }
    expect(found(q: { flying: "1" })).to eq(%w[Rey])
    expect(response.body).to include(">Clear<")
    expect(found(q: { flying: "1", name_or_ship_name_cont: "solo" })).to be_empty
    expect(response.body).to include("Show every pilot")
  end

  it "sorts by every heading, both ways", :aggregate_failures do
    deliver(han)
    deliver(finn)
    deliver(finn, late: true)
    3.times { deliver(rey, late: true) }
    create(:job, :in_transit, pilot: han)
    2.times { create(:job, :in_transit, pilot: rey) }
    create(:job, pilot: han, status: :cancelled)

    { name: %w[Finn Han Rey], ship_name: %w[Han Rey Finn], status: %w[Han Finn Rey], jobs_count: %w[Finn Han Rey],
      flying_count: %w[Finn Han Rey], on_time: %w[Rey Finn Han] }.each do |column, order|
      expect(found(q: { s: "#{column} asc" }).map { |name| name.split.first }).to eq(order), column.to_s
      expect(found(q: { s: "#{column} desc" }).map { |name| name.split.first }).to eq(order.reverse), column.to_s
    end
    sorts = Nokogiri::HTML(response.body).css("thead a").map { |link| link["href"][/s%5D=(\w+)/, 1] }
    expect(sorts).to eq(%w[name ship_name status jobs_count flying_count on_time])
  end

  it "shows 10 to a page, and keeps the filters and sort between pages", :aggregate_failures do
    create_list(:pilot, 11)

    expect(found(q: { status_eq: 0, s: "name desc" }).size).to eq(10)
    next_page = Nokogiri::HTML(response.body).at_css("a[rel=next]")["href"]
    get next_page
    expect(assigns(:pilots).map(&:name)).to eq(Pilot.active.order(name: :desc).offset(10).pluck(:name))
    expect(assigns(:pilots).size).to eq(2)
  end

  it "ignores nonsense in the address", :aggregate_failures do
    expect(found(q: "nonsense").size).to eq(3)
    expect(found(q: { s: "created_at asc", id_eq: han.id }).size).to eq(3)
  end

  describe "a pilot's page" do
    def jobs_found(**query)
      get pilot_path(han, tab: "jobs", q: query)
      expect(response).to have_http_status(:ok)
      assigns(:jobs).map(&:reference)
    end

    it "shows the summary, and a picture with a credit", :aggregate_failures do
      han.update!(call_sign: "Lucky", species: "Human", homeworld: "Corellia", licence: "Heavy freight", flight_hours: 12_000, phone: "555-0199",
                  joined_on: Date.new(2020, 5, 1), about: "Says <b>never</b> tell me the odds.",
                  picture_url: "https://pictures.example/han.png", wiki_url: "https://wiki.example/Han")
      2.times { deliver(han) }
      deliver(han, late: true)
      create(:job, :in_transit, pilot: han)
      get pilot_path(han)

      expect(response.body).to include("Falcon", "Lucky", "Human", "Corellia", "License", "Heavy freight", "12,000", "Comlink", "555-0199", "May 2020", "67%", "30 metric tons", "&lt;b&gt;never")
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("main img")["src"]).to eq("https://pictures.example/han.png")
      expect(page.at_css("a[href='https://wiki.example/Han']").text).to eq("Wookieepedia")
    end

    it "lists only their jobs, with filters and sorting", :aggregate_failures do
      goats = create(:customer, name: "Space Goat Dairy")
      create(:job, :in_transit, pilot: han, customer: goats, reference: "LF-1", cargo: "Cheese", destination: "Kessel", promised_at: 1.day.ago)
      create(:job, pilot: han, reference: "LF-2", cargo: "Bells", destination: "Bespin")
      create(:job, pilot: rey, reference: "LF-3")

      expect(jobs_found).to eq(%w[LF-2 LF-1])
      expect(jobs_found(reference_or_cargo_or_customer_name_cont: "goat")).to eq(%w[LF-1])
      expect(jobs_found(status_eq: Job.statuses["scheduled"])).to eq(%w[LF-2])
      expect(jobs_found(destination_eq: "Kessel")).to eq(%w[LF-1])
      expect(jobs_found(late: "1")).to eq(%w[LF-1])
      expect(jobs_found(s: "cargo desc")).to eq(%w[LF-1 LF-2])

      page = Nokogiri::HTML(response.body)
      expect(page.css("#details thead a").pluck("href")).to all(start_with("/pilots/#{han.id}?"))
      expect(page.css("#details thead th").map { |th| th.text[/\w+/] }).to eq(%w[Job Customer Cargo Route Light Promised Status])
      expect(page.at_css("select[name='q[pilot_id_eq]']")).to be_nil
      expect(jobs_found(destination_eq: "Vega")).to be_empty
      expect(response.body).to include("No jobs match these filters.")
    end

    it "copes with a pilot who has no details or jobs", :aggregate_failures do
      get pilot_path(rey, tab: "jobs")
      expect(response.body).to include("No jobs yet.")
      get pilot_path(rey)

      expect(response.body).to include("Nothing is scheduled.", "flown for us yet", "None yet", "0 metric tons")
      expect(Nokogiri::HTML(response.body).css("main img")).to be_empty
      expect(response.body).not_to include("call sign", "Homeworld")
    end
  end
end
