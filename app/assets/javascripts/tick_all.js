// Lets a list's top box tick every row, and says on the button how many are ticked. Without this, the boxes still work.

document.querySelectorAll("form[data-tick-all]").forEach((form) => {
  const all = form.querySelector("[data-tick-all-box]")
  const rows = [...form.querySelectorAll("input[name='reminder_ids[]']")]
  const button = form.querySelector("[data-tick-all-button]")

  function update() {
    const ticked = rows.filter((row) => row.checked).length
    all.checked = ticked === rows.length
    all.indeterminate = ticked > 0 && ticked < rows.length
    button.disabled = ticked === 0
    button.textContent = ticked === 0 ? "Approve and record as sent" : `Approve ${ticked} and record as sent`
  }

  all.hidden = false
  all.addEventListener("change", () => {
    rows.forEach((row) => { row.checked = all.checked })
    update()
  })
  form.addEventListener("change", update)
  // The back button can bring the page back with its boxes still ticked.
  window.addEventListener("pageshow", update)
  update()
})
