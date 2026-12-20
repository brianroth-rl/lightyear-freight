# Stands in for the Claude API. WebMock blocks the real one in every test.
module ClaudeHelpers
  CLAUDE_URL = "https://api.anthropic.com/v1/messages".freeze

  def finding(note, **changes)
    {
      quote: note.body, note_id: note.id, explanation: "The station kept us waiting.",
      charge_type: "docking_wait", quantity: 9
    }.merge(changes)
  end

  def stub_claude(*findings, stop_reason: "end_turn", text: { findings: }.to_json)
    body = {
      id: "msg_test", type: "message", role: "assistant", model: "claude-opus-5-5",
      content: [{ type: "thinking", thinking: "Nine hours is a long time.", signature: "x" }, { type: "text", text: }],
      stop_reason:, stop_sequence: nil, usage: { input_tokens: 1_000, output_tokens: 500 }
    }
    stub_request(:post, CLAUDE_URL).to_return(status: 200, body: body.to_json, headers: { "content-type" => "application/json" })
  end

  # Answers each request from the job that was sent. The block returns the whole answer.
  def stub_claude_by_job
    stub_request(:post, CLAUDE_URL).to_return do |request|
      job = JSON.parse(JSON.parse(request.body)["messages"].first["content"][/\{.*\}/m])
      body = {
        id: "msg_test", type: "message", role: "assistant", model: "claude-opus-5-5", stop_reason: "end_turn", stop_sequence: nil,
        content: [{ type: "text", text: yield(job).to_json }], usage: { input_tokens: 1_000, output_tokens: 500 }
      }
      { status: 200, body: body.to_json, headers: { "content-type" => "application/json" } }
    end
  end

  def stub_claude_error(status, message)
    body = { type: "error", error: { type: "api_error", message: } }
    stub_request(:post, CLAUDE_URL).to_return(status:, body: body.to_json, headers: { "content-type" => "application/json" })
  end
end
