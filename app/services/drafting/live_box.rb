module Drafting
  # Shows a draft in the page's text box while Claude is still writing it, through Action Cable.
  # Every time the fields are drawn they get a new token, so an update that arrives late finds no box to change.
  class LiveBox
    # How often the page is sent the draft so far, in seconds.
    SHOW_EVERY = 0.1

    def self.stream_name(token) = ["draft", token]

    # What has arrived of one text in an unfinished JSON answer, or nil if it hasn't started.
    def self.read(json, name)
      text = json[/"#{name}"\s*:\s*"((?:[^"\\]|\\u\h{4}|\\[^u])*)/, 1]
      text && JSON.parse("\"#{text}\"").scrub("")
    end

    def initialize(token, partial:)
      @token = token
      @partial = partial
      @shown_at = 0
    end

    def show(text)
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return if text.blank? || now - @shown_at < SHOW_EVERY

      @shown_at = now
      Turbo::StreamsChannel.broadcast_update_to(self.class.stream_name(@token), target: "draft_#{@token}", partial: @partial, locals: { text: })
    end
  end
end
