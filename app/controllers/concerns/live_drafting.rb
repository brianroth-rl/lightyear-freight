# For forms with a button that asks Claude to write something. With JavaScript, the text appears as
# Claude writes it, and then only the fields are replaced. Without it, the whole page is shown again.
# Nothing is saved until the manager saves it.
module LiveDrafting
  extend ActiveSupport::Concern

  private

  # The block does the drafting. It is given the box to show the text in, or nil without JavaScript.
  def show_draft(page:, fields:, box:)
    @draft = yield(live_box(box))
    render_draft(page, fields, :ok)
  rescue ClaudeCall::Failed => e
    @draft_error = e.message
    render_draft(page, fields, :unprocessable_content)
  end

  def live_box(partial)
    token = params[:draft_token].to_s[/\A\h{32}\z/]
    Drafting::LiveBox.new(token, partial:) if token && request.format.turbo_stream?
  end

  def render_draft(page, fields, status)
    respond_to do |format|
      format.turbo_stream { render fields, status: }
      format.html { render page, status: }
    end
  end
end
