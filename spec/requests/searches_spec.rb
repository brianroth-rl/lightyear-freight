require "rails_helper"

RSpec.describe "Searching from any page" do
  let(:hutts) { create(:customer, name: "Hutt Clan") }
  let(:borvo) { create(:pilot, name: "Borvo the Hutt") }
  let!(:job) { create(:job, :delivered, reference: "LF-77", customer: hutts, pilot: borvo, cargo: "Blaster rifles") }
  let!(:invoice) { create(:invoice, job:, number: "INV-77") }

  def page = Nokogiri::HTML(response.body)

  def search(term) = get(search_path(term:))

  it "has a box on every page" do
    get root_path
    expect(page.at_css("header form[role=search]")["action"]).to eq("/search")
  end

  it "goes straight to an exact name or number, whatever the capitals", :aggregate_failures do
    create(:destination, name: "Nal Hutta")
    { "lf-77" => "/jobs/LF-77", " INV-77 " => "/invoices/INV-77", "hutt clan" => account_path(hutts),
      "Borvo the Hutt" => pilot_path(borvo), "nal hutta" => "/destinations/nal-hutta" }.each do |term, path|
      search(term)
      expect(response).to redirect_to(path), term
    end
  end

  it "goes straight to the only match" do
    search("borv")
    # The pilot, and the job they flew
    expect(page.css("h2").map(&:text)).to eq(["Pilots (1)", "Jobs (1)"])
    create(:pilot, name: "Rune Haako", ship_name: "Borvian shuttle")
    search("borv")
    expect(page.css("h2").first.text).to eq("Pilots (1)")
    search("haak")
    expect(response).to redirect_to(pilot_path(Pilot.find_by(name: "Rune Haako")))
  end

  it "lists several matches by kind, linking to each and to the rest", :aggregate_failures do
    create_list(:job, 6, customer: hutts)
    search("hutt")
    expect(page.css("h2").map(&:text)).to eq(["Accounts (1)", "Pilots (1)", "Jobs (7)", "Invoices (1)"])
    expect(page.css("main a").pluck("href")).to include(account_path(hutts), pilot_path(borvo), "/invoices/INV-77")
    get page.css("main a").find { |link| link.text == "See all 7" }["href"]
    expect(assigns(:jobs).size).to eq(7)
  end

  it "says so when nothing matches or nothing was typed", :aggregate_failures do
    search("<b>Jar Jar</b>")
    expect(response.body).to include("Nothing in the galaxy matches", "&lt;b&gt;Jar Jar")
    search("100%")
    expect(response.body).to include("Nothing in the galaxy matches")
    [{}, { term: " " }, { term: { a: 1 } }].each do |params|
      get search_path(params)
      expect(response).to have_http_status(:ok)
    end
  end
end
