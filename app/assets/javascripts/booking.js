// Makes the booking page live. Turbo shows Claude's replies. This adds the rest.

const REFRESH_EVERY = 10_000

// Enter sends the message, and Shift+Enter starts a new line.
document.addEventListener("keydown", (event) => {
  if (event.key !== "Enter" || event.shiftKey || event.isComposing) return
  if (!event.target.matches("[data-chat] textarea")) return

  event.preventDefault()
  event.target.form.requestSubmit()
})

// Saves each booking field as soon as it is changed, so Claude always knows what the manager set.
document.addEventListener("change", async (event) => {
  const form = event.target.closest("form[data-autosave]")
  if (!form) return

  const body = new FormData()
  for (const name of ["_method", "authenticity_token"]) body.append(name, form.elements[name].value)
  body.append(event.target.name, event.target.value)
  showChanges(await fetch(form.action, { method: "POST", body, headers: { Accept: "text/vnd.turbo-stream.html" } }))
})

// While waiting for Claude, checks now and then in case a live update was missed.
setInterval(async () => {
  if (!document.querySelector("[data-chat-waiting]")) return

  const url = document.getElementById("chat_live").dataset.refreshUrl
  showChanges(await fetch(url, { headers: { Accept: "text/vnd.turbo-stream.html" } }))
}, REFRESH_EVERY)

async function showChanges(response) {
  if (response.status !== 204) window.Turbo.renderStreamMessage(await response.text())
}

// Updates never take away what the manager is typing, or their place in the form.
document.addEventListener("turbo:before-stream-render", (event) => {
  const active = document.activeElement
  const target = document.getElementById(event.target.getAttribute("target"))
  const typing = active?.matches("input, textarea") && active.value !== active.defaultValue
  if (typing && target?.id.startsWith("field_") && target.contains(active)) return event.preventDefault()

  const render = event.detail.render
  event.detail.render = async (stream) => {
    const id = active?.id
    await render(stream)
    if (id && document.activeElement?.id !== id) document.getElementById(id)?.focus()
  }
})
