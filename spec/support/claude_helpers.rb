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

  # Streams one reply for each list of blocks, in order. A list with a tool request in it asks for tools.
  def stub_claude_stream(*replies, stop_reason: nil)
    responses = replies.map do |blocks|
      reason = stop_reason || (blocks.any? { |block| block[:type] == "tool_use" } ? "tool_use" : "end_turn")
      { status: 200, body: claude_events(blocks, reason), headers: { "content-type" => "text/event-stream" } }
    end
    stub_request(:post, CLAUDE_URL).to_return(*responses)
  end

  # Streams the blocks that the block returns for each request. It is given what was sent.
  def stub_claude_chat
    stub_request(:post, CLAUDE_URL).to_return do |request|
      blocks = yield(JSON.parse(request.body))
      reason = blocks.any? { |block| block[:type] == "tool_use" } ? "tool_use" : "end_turn"
      { status: 200, body: claude_events(blocks, reason), headers: { "content-type" => "text/event-stream" } }
    end
  end

  def use_tool(name, id: "toolu_#{name}", **input)
    { type: "tool_use", id:, name:, input: }
  end

  def claude_events(blocks, stop_reason)
    usage = { input_tokens: 100, cache_creation_input_tokens: 1_000, cache_read_input_tokens: 2_000, output_tokens: 1 }
    message = { id: "msg_test", type: "message", role: "assistant", model: "claude-opus-5-5", content: [], stop_reason: nil, stop_sequence: nil, usage: }
    events = [{ type: "message_start", message: }]
    blocks.each_with_index do |block, index|
      empty, delta = if block[:type] == "text"
                       [block.merge(text: ""), { type: "text_delta", text: block[:text] }]
                     else
                       [block.merge(input: {}), { type: "input_json_delta", partial_json: block[:input].to_json }]
                     end
      events << { type: "content_block_start", index:, content_block: empty } << { type: "content_block_delta", index:, delta: }
      events << { type: "content_block_stop", index: }
    end
    events << { type: "message_delta", delta: { stop_reason:, stop_sequence: nil }, usage: { output_tokens: 50 } } << { type: "message_stop" }
    events.map { |event| "event: #{event[:type]}\ndata: #{event.to_json}\n\n" }.join
  end

  def stub_claude_error(status, message)
    body = { type: "error", error: { type: "api_error", message: } }
    stub_request(:post, CLAUDE_URL).to_return(status:, body: body.to_json, headers: { "content-type" => "application/json" })
  end
end
