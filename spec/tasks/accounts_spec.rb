require "rails_helper"
require "rake"
require Rails.root.join("db/seeds/generator")

RSpec.describe "rake accounts:load" do
  before { Rails.application.load_tasks unless Rake::Task.task_defined?("accounts:load") }

  def run_task
    Rake::Task["accounts:load"].tap(&:reenable).invoke
  end

  it "adds what is missing and changes nothing else", :aggregate_failures do
    mine = create(:account, name: "Fabritech", home_system: "Hoth")
    create(:item, account: mine, name: "Q4-E quadnoculars")

    expect { run_task }.to output("Added 11 sellers and 51 items.\n").to_stdout
    expect(mine.reload).to have_attributes(home_system: "Hoth", contact_name: "Pat Nebula")
    expect(mine.items.count).to eq(4)
    expect { run_task }.to output("Added 0 sellers and 0 items.\n").to_stdout
  end

  it "bases every seller in a system we serve" do
    Seeds::Generator.add_sellers
    expect(Account.selling.pluck(:home_system) - Seeds::Generator.destinations.pluck("name")).to be_empty
  end
end
