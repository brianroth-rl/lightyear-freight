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
    get links.first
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
end
