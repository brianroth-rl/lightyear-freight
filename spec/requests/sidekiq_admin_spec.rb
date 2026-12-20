require "rails_helper"

RSpec.describe "Sidekiq admin" do
  it "is mounted in the app" do
    get "/sidekiq"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Sidekiq")
  end
end
