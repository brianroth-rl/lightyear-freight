require "rails_helper"

RSpec.describe "Notes" do
  let(:job) { create(:job) }

  it "adds a note to the job" do
    expect { post job_notes_path(job), params: { note: { source: "dispatcher", author_name: "Dispatch desk", body: "All quiet." } } }
      .to change(job.notes, :count).by(1)

    expect(response).to redirect_to(job_path(job, anchor: "details"))
    expect(job.notes.last).to be_dispatcher
  end

  it "explains what is wrong with an empty note, and keeps what was typed" do
    post job_notes_path(job), params: { note: { source: "pilot", author_name: "Captain Typo", body: "" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Body can&#39;t be blank", "Captain Typo")
    expect(Nokogiri::HTML(response.body).css("details[open]").pluck("id")).to eq(["add-note"])
    expect(job.notes.count).to eq(0)
  end

  it "rejects a source that doesn't exist" do
    post job_notes_path(job), params: { note: { source: "ghost", author_name: "Boo", body: "Boo." } }

    expect(response).to have_http_status(:unprocessable_content)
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

    describe "with JavaScript" do
      include ActionCable::TestHelper

      let(:token) { "a" * 32 }

      def draft_live(token: self.token)
        post job_notes_path(job), params: { note: { source: "pilot", author_name: "", body: "goats" }, draft: "1", draft_token: token }, as: :turbo_stream
      end

      def shown = broadcasts(Turbo::StreamsChannel.send(:stream_name_from, ["draft", token]))

      it "shows the note as it is written, then replaces only the fields", :aggregate_failures do
        request = stub_claude_stream([{ type: "text", text: { note: "The \"goats\" are <b>fine</b>." }.to_json }])
                  .with { |sent| JSON.parse(sent.body).dig("output_config", "format", "schema", "required") == ["note"] }
        expect { draft_live }.not_to change(Note, :count)

        expect(request).to have_been_requested.once
        expect(shown.sole).to include("draft_#{token}", "goats", "&lt;b&gt;fine").or include("draft_#{token}", "goats", "\\u0026lt;b")
        expect(response.media_type).to eq("text/vnd.turbo-stream.html")
        stream = Nokogiri::HTML5.fragment(response.body).at_css("turbo-stream")
        expect(stream["target"]).to eq("draft_fields")
        expect(stream.to_html).to include("The \"goats\" are &lt;b&gt;fine&lt;/b&gt;.", "Claude wrote this draft for", job.pilot.name)
        expect(stream.to_html).not_to include(token)
      end

      it "gives back what was typed when it goes wrong", :aggregate_failures do
        stub_claude_error(500, "Overloaded")
        draft_live(token: "../nonsense")
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Claude returned an error (500)", "goats")
      end
    end

    describe "when nothing was typed" do
      def sent = JSON.parse(WebMock::RequestRegistry.instance.requested_signatures.hash.keys.last.body)["messages"].first["content"]

      before { stub_claude(text: { note: "Paid the toll." }.to_json) }

      it "gives Claude something that happened, and says that it was made up", :aggregate_failures do
        allow_any_instance_of(Drafting::InventedEvent).to receive(:call).and_return("A toll cost 90 credits.")
        create(:note, job:, body: "The crates hum.")
        draft
        expect(sent).to include('"what_happened": "A toll cost 90 credits."', '"manager_typed": null', "The crates hum.")
        expect(response.body).to include("Invented for this draft: A toll cost 90 credits.")
      end

      it "uses only what was typed if there is something, and starts again from an unchanged draft", :aggregate_failures do
        allow_any_instance_of(Drafting::InventedEvent).to receive(:call).and_return("A toll cost 90 credits.")
        draft(body: "goats escaped")
        expect(sent).to include('"what_happened": null', '"manager_typed": "goats escaped"')
        expect(response.body).not_to include("Invented for this draft")
        last_draft = Nokogiri::HTML(response.body).at_css("input[name=last_draft]")["value"]
        expect(last_draft).to eq("Paid the toll.")

        post job_notes_path(job), params: { note: { source: "pilot", author_name: "", body: last_draft }, last_draft:, draft: "1" }
        expect(sent).to include("A toll cost 90 credits.", '"manager_typed": null')
        post job_notes_path(job), params: { note: { source: "pilot", author_name: "", body: "Paid the toll twice." }, last_draft:, draft: "1" }
        expect(sent).to include('"manager_typed": "Paid the toll twice."', '"what_happened": null')
      end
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
