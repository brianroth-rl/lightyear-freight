require "rails_helper"

RSpec.describe "System charges" do
  let(:destination) { create(:destination, name: "Ord Mantell") }

  def section
    get destination_path(destination, tab: "charges")
    Nokogiri::HTML(response.body).at_css("#system-charges")
  end

  def rows
    section.css("tbody tr").map { |row| row.css("td").first(5).map { |cell| cell.text.squish } }
  end

  def add(**charge)
    post destination_system_charges_path(destination), params: { system_charge: { kind: "tariff", amount: "7.5", starts_on: Date.current }.merge(charge) }
  end

  it "adds each kind of charge", :aggregate_failures do
    expect(section.text).to include("No charges here.")
    add
    expect(response).to redirect_to("/destinations/ord-mantell?tab=charges#details")
    expect(flash[:notice]).to eq("Tariff added.")
    add(kind: "transit_fee", amount: "40")
    add(kind: "docking_fee", amount: "1200")

    today = Date.current.strftime("%-d %b %Y")
    expect(rows).to eq([["Tariff", "7.5 credits per metric ton", today, "Further notice", "Current"],
                        ["Docking fee", "1,200 credits", today, "Further notice", "Current"], ["Transit fee", "40 credits", today, "Further notice", "Current"]])
    expect(Nokogiri::HTML(response.body).at_css("[aria-label=Summary]").text.squish).to include("Tariff per metric ton 7.5 credits")
  end

  it "explains a problem and keeps what was typed", :aggregate_failures do
    add(kind: "docking_fee", amount: "80.5", starts_on: Date.yesterday)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Amount has to be in whole credits", "Start date can&#39;t be in the past", 'value="80.5"')
    expect(Nokogiri::HTML(response.body).at_css("option[selected]")["value"]).to eq("docking_fee")
    add(kind: "bribe")
    expect(response).to have_http_status(:unprocessable_content)
    expect(SystemCharge.count).to eq(0)
  end

  it "shows past, current and coming amounts, and only lets coming ones be changed", :aggregate_failures do
    travel_to(Time.utc(2026, 12, 1)) { create(:system_charge, destination:, amount: 5) }
    travel_to(Time.utc(2026, 12, 10)) { create(:system_charge, destination:, amount: 0) }
    travel_to(Time.utc(2026, 12, 20))
    coming = create(:system_charge, destination:, amount: 8, starts_on: Date.new(2027, 1, 1))

    expect(rows.map { |row| row.drop(2) }).to eq([["1 Jan 2027", "Further notice", "Coming"], ["10 Dec 2026", "31 Dec 2026", "Current"], ["1 Dec 2026", "9 Dec 2026", "Past"]])
    expect(section.css("tbody a").pluck("href")).to eq([edit_destination_system_charge_path(destination, coming)])
    expect(section.css("tbody form").size).to eq(1)
  end

  it "changes and deletes a coming amount, but not its kind", :aggregate_failures do
    charge = create(:system_charge, destination:, kind: :docking_fee, amount: 60, starts_on: Date.tomorrow)
    get edit_destination_system_charge_path(destination, charge)
    expect(response.body).to include("Change a docking fee", 'value="60"')
    patch destination_system_charge_path(destination, charge), params: { system_charge: { amount: "90", kind: "tariff" } }
    expect(charge.reload).to have_attributes(amount: 90, kind: "docking_fee")
    delete destination_system_charge_path(destination, charge)
    expect(SystemCharge.count).to eq(0)
  end

  it "leaves an amount that has started alone", :aggregate_failures do
    charge = create(:system_charge, destination:, amount: 5)
    patch destination_system_charge_path(destination, charge), params: { system_charge: { amount: "9" } }
    expect(flash[:alert]).to include("already started")
    delete destination_system_charge_path(destination, charge)
    expect(charge.reload.amount).to eq(5)

    get edit_destination_system_charge_path(create(:destination), charge)
    expect(response).to have_http_status(:not_found)
  end
end
