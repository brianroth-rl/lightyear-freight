require "rails_helper"

RSpec.describe BookingChat::Tools do
  let(:booking) { Booking.create! }
  let(:tools) { described_class.new(booking) }
  let!(:customer) { create(:customer, name: "The Left Sock Foundation", contact_name: "Lefty") }
  let!(:seller) { create(:account, name: "Boot & Sock", home_system: "Naboo", items: [Item.new(name: "Wool socks", unit_weight_kg: 0.2), Item.new(name: "Boots")]) }
  let!(:pilot) { create(:pilot, name: "Ric Olie", licence: "Light freight") }

  before { create(:job, customer:, pilot:, origin: "Naboo", destination: "Kessel", mass_tonnes: 40, quoted_price: 1_400, promised_at: 1.month.ago) }

  def run(name, **input)
    result = tools.answer([use_tool(name, **input).deep_stringify_keys]).sole
    result[:is_error] ? result[:content] : JSON.parse(result[:content])
  end

  it "looks things up", :aggregate_failures do
    expect(run("find_customers", search: "left SOCK")["matches"].sole).to include("id" => customer.id, "contact" => "Lefty", "past_due_credits" => 0)
    expect(run("find_customers", search: "100%")).to eq("matches" => [], "every_customer" => [seller, customer].map { |one| { "id" => one.id, "name" => one.name } })
    expect(run("past_jobs", customer_id: customer.id).sole).to include("origin" => "Naboo", "price_credits" => 1_400, "late" => true)
    create(:pilot, status: :grounded)
    expect(run("pilots").sole).to include("name" => "Ric Olie", "license" => "Light freight", "jobs_in_progress" => 1, "flying_now" => false)
    create(:job, :in_transit, pilot:)
    expect(run("pilots").sole).to include("jobs_in_progress" => 2, "flying_now" => true)
    expect(run("suggest_price", weight_metric_tons: 40)).to include("suggested_credits" => 1_400)
  end

  it "finds who sells an item, and never takes one that isn't on the list", :aggregate_failures do
    other = create(:account, name: "Hats", items: [Item.new(name: "Top hats")])
    expect(run("find_sellers", search: "SOCKS wool")["matches"].sole)
      .to eq("id" => seller.id, "name" => "Boot & Sock", "home_system" => "Naboo", "items" => [{ "name" => "Boots" }, { "name" => "Wool socks", "unit_weight_kg" => 0.2 }])
    expect(run("find_sellers", search: "sock boots")["matches"].pluck("id")).to eq([seller.id])
    expect(run("find_sellers", search: "spoons")["every_seller"].pluck("id")).to eq([seller.id, other.id])
    expect(run("find_sellers", search: "")["matches"]).to be_empty

    expect(run("update_booking", item: "Boots")["refused"]["item"]).to include("before the seller")
    result = run("update_booking", seller_id: seller.id, item: "Spoons")
    expect(result["refused"].keys).to eq(["item"])
    expect(result["refused"]["item"]).to include("isn't on Boot & Sock's list, which has Boots and Wool socks")
    expect(run("update_booking", seller_id: customer.id)["refused"]["seller"]).to include("nothing to sell")
    expect(run("update_booking", customer_id: seller.id)["refused"]["customer"]).to include("can't also be the customer")
    expect(booking.reload).to have_attributes(seller:, customer: nil, cargo: nil, origin: "Naboo")
  end

  it "lists the most available pilots first" do
    busy_longer = create(:pilot, name: "Aaa")
    create(:job, pilot: busy_longer, promised_at: 9.days.from_now)
    create(:job, pilot: create(:pilot, name: "Bbb"), promised_at: 2.days.from_now)
    create(:job, pilot: create(:pilot, name: "Ccc"), status: :cancelled, promised_at: 9.days.from_now)
    create(:job, :delivered, pilot: create(:pilot, name: "Ddd"))
    create(:job, pilot:)

    expect(run("pilots").pluck("name")).to eq(["Ccc", "Ddd", "Bbb", "Aaa", "Ric Olie"])
  end

  it "explains a request it can't answer", :aggregate_failures do
    expect(run("past_jobs", customer_id: 0)).to eq("There is no customer with that id.")
    expect(run("suggest_price", weight_metric_tons: 0)).to include("at least 1")
    expect(run("book_job")).to eq("There is no tool called book_job.")
    expect(tools.answer([{ "id" => "x", "name" => "pilots", "input" => "{" }]).sole).to include(is_error: true)
  end

  describe "update_booking" do
    it "fills in the booking, with 17:00 and the suggested price when none is given", :aggregate_failures do
      friday = 5.days.from_now.to_date
      result = run("update_booking", customer_id: customer.id, seller_id: seller.id, item: "Boots", weight_metric_tons: 40, origin: "Naboo",
                                     destination: "Kessel", promised_at: friday.iso8601, pilot_id: pilot.id)

      expect(result["refused"]).to be_empty
      expect(result["booking"]).to include("customer" => { "id" => customer.id, "name" => customer.name, "home_system" => "Vega" }, "price_credits" => 1_400)
      expect(booking.reload).to have_attributes(
        customer:, seller:, pilot:, cargo: "Boots", promised_at: friday.in_time_zone.change(hour: 17), quoted_price: 1_400, hand_set: []
      )
      expect(tools.changed_fields).to match_array(Booking::FIELDS - ["quantity"])
    end

    it "saves the good values and says why the others were refused", :aggregate_failures do
      result = run("update_booking", seller_id: seller.id, item: "Boots", origin: "Earth", destination: "Kessel", promised_at: "2026-02-31", weight_metric_tons: -3, customer_id: 0)

      expect(result["changed"]).to contain_exactly("seller", "item", "origin", "destination")
      expect(result["refused"].keys).to contain_exactly("origin", "promised_at", "weight_metric_tons", "customer")
      expect(result["refused"]["origin"]).to include("isn't a system we serve")
      expect(run("update_booking", origin: "Kessel")["refused"]).to include("origin" => a_string_including("different from the origin"))
      expect(booking.reload).to have_attributes(cargo: "Boots", origin: "Naboo", destination: "Kessel")
    end

    it "leaves fields set by hand alone unless the manager asked", :aggregate_failures do
      booking.change_by_hand(seller_id: seller.id, cargo: "Boots")
      booking.save!
      expect(run("update_booking", item: "Wool socks", clear: ["item"])["refused"]["item"]).to include("by hand")
      expect(booking.reload.cargo).to eq("Boots")

      expect(run("update_booking", item: "Wool socks", replace_hand_set: true)["refused"]).to be_empty
      expect(booking.reload).to have_attributes(cargo: "Wool socks", hand_set: ["seller_id"])
    end

    it "keeps a price the manager named when the weight changes, and can clear fields", :aggregate_failures do
      run("update_booking", weight_metric_tons: 40)
      expect(run("set_price", price_credits: 0)["refused"]).to include("price_credits")
      run("set_price", price_credits: 2_000)
      run("update_booking", weight_metric_tons: 50)
      expect(booking.reload).to have_attributes(mass_tonnes: 50, quoted_price: 2_000, hand_set: ["quoted_price"])
      run("update_booking", clear: %w[weight_metric_tons])
      expect(booking.reload.mass_tonnes).to be_nil
    end

    it "works out the weight from a quantity, and lets a weight replace it", :aggregate_failures do
      result = run("update_booking", seller_id: seller.id, item: "Wool socks", quantity: 12_001)
      expect(result["booking"]).to include("quantity" => 12_001, "weight_metric_tons" => 3, "price_credits" => 1_400)
      expect(run("suggest_price", item: "Wool socks", quantity: 12_001)).to include("weight_metric_tons" => 3)
      expect(run("suggest_price", item: "Boots", quantity: 1)).to include("don't know what that item weighs")
      expect(run("update_booking", quantity: 900_000_000)["refused"].keys).to eq(["quantity"])
      expect(booking.reload).to have_attributes(quantity: 12_001, mass_tonnes: 3, hand_set: [])
      run("update_booking", weight_metric_tons: 7)
      expect(booking.reload).to have_attributes(quantity: nil, mass_tonnes: 7)
    end

    it "doesn't replace a weight set by hand by sending a quantity, or the other way round", :aggregate_failures do
      booking.change_by_hand(seller_id: seller.id, cargo: "Wool socks", mass_tonnes: 9)
      booking.save!
      expect(run("update_booking", quantity: 5_000)["refused"]["quantity"]).to include("set weight_metric_tons by hand")
      expect(run("update_booking", quantity: 5_000, replace_hand_set: true)["booking"]).to include("weight_metric_tons" => 1)
      expect(booking.reload.hand_set).to match_array(%w[seller_id cargo])
      booking.change_by_hand(quantity: 20_000)
      booking.save!
      expect(run("update_booking", weight_metric_tons: 9)["refused"]["weight_metric_tons"]).to include("set quantity by hand")
      expect(booking.reload).to have_attributes(quantity: 20_000, mass_tonnes: 4)
    end

    it "leaves a price set by hand alone unless the manager asked", :aggregate_failures do
      booking.change_by_hand(quoted_price: 2_500)
      booking.save!
      expect(run("set_price", price_credits: 1)["refused"]["price_credits"]).to include("by hand")
      expect(booking.reload.quoted_price).to eq(2_500)
      run("set_price", price_credits: 1_750, replace_hand_set: true)
      expect(booking.reload.quoted_price).to eq(1_750)
    end

    it "does nothing to a finished booking" do
      booking.discarded!
      expect(run("update_booking", item: "Boots")).to eq("This booking is already discarded.")
    end
  end
end
