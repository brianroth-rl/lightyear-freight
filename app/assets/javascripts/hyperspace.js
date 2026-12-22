// Shows a jump to hyperspace while another page loads. Quick pages arrive before it starts.

const SHOW_AFTER = 150
const GIVE_UP_AFTER = 8_000

let timers = []

function dropOut() {
  timers.forEach(clearTimeout)
  timers = []
  document.querySelector(".hyperspace")?.remove()
}

window.addEventListener("beforeunload", () => {
  dropOut()
  timers = [setTimeout(jump, SHOW_AFTER), setTimeout(dropOut, GIVE_UP_AFTER)]
})

function jump() {
  const streaks = document.createElement("div")
  streaks.className = "hyperspace"
  streaks.setAttribute("aria-hidden", "true")
  document.body.append(streaks)
}

// The back button can bring back a page just as it was left.
window.addEventListener("pageshow", dropOut)
