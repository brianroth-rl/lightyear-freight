require "rails_helper"

RSpec.describe "Notes" do
  let(:job) { create(:job) }

  it "adds a note to the job" do
    expect { post job_notes_path(job), params: { note: { source: "dispatcher", author_name: "Dispatch desk", body: "All quiet." } } }
      .to change(job.notes, :count).by(1)

    expect(response).to redirect_to(job_path(job, anchor: "notes"))
    expect(job.notes.last).to be_dispatcher
  end

  it "explains what is wrong with an empty note, and keeps what was typed" do
    post job_notes_path(job), params: { note: { source: "pilot", author_name: "Captain Typo", body: "" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Body can&#39;t be blank", "Captain Typo")
    expect(job.notes.count).to eq(0)
  end

  it "rejects a source that doesn't exist" do
    post job_notes_path(job), params: { note: { source: "ghost", author_name: "Boo", body: "Boo." } }

    expect(response).to have_http_status(:unprocessable_entity)
  end
end
