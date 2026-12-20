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
    expect(Nokogiri::HTML(response.body).css("details[open]").pluck("id")).to eq(["add-note"])
    expect(job.notes.count).to eq(0)
  end

  it "rejects a source that doesn't exist" do
    post job_notes_path(job), params: { note: { source: "ghost", author_name: "Boo", body: "Boo." } }

    expect(response).to have_http_status(:unprocessable_entity)
  end

  describe "drafting with Claude" do
    def draft(**note)
      post job_notes_path(job), params: { note: { source: "customer_call", author_name: "", body: "" }.merge(note), draft: "1" }
    end

    it "fills in the note and its author, and saves nothing", :aggregate_failures do
      stub_claude(text: { note: " Pat asked after the cheese. " }.to_json)

      expect { draft }.not_to change(Note, :count)
      expect(response.body).to include("Pat asked after the cheese.", "Pat Nebula", "Check it before you save it")
      expect(Nokogiri::HTML(response.body).css("details[open]").pluck("id")).to eq(["add-note"])
    end

    it "explains an empty draft or a made-up source", :aggregate_failures do
      stub_claude(text: { note: " " }.to_json)
      draft(body: "Keep me")
      expect(response.body).to include("Claude sent back an empty note", "Keep me")

      draft(source: "ghost")
      expect(response.body).to include("Choose who the note is from first")
    end
  end
end
