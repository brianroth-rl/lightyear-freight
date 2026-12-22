// Shows that Claude is writing, and keeps the form still until it has finished. Turbo sends the form, shows the text as
// it's written, and puts the finished draft in the fields.

let waiting = null

document.addEventListener("turbo:submit-start", ({ target: form, detail }) => {
  if (detail.formSubmission.submitter?.name !== "draft") return

  const fields = form.querySelector("#draft_fields")
  const box = fields.querySelector("[data-draft-box]")
  waiting = { box, typed: [...box.childNodes], locked: [...form.elements].filter((element) => !element.disabled) }
  waiting.locked.forEach((element) => { element.disabled = true })
  fields.querySelector("[data-draft-writing]").hidden = false
  fields.querySelector("[data-draft-lost]").hidden = true
  fields.querySelector("[data-draft-result]")?.remove()
})

document.addEventListener("turbo:submit-end", ({ target: form, detail }) => {
  if (detail.formSubmission.submitter?.name !== "draft" || !waiting) return

  waiting.locked.forEach((element) => { element.disabled = false })
  // Without a reply the fields aren't replaced, so what the manager typed has to be put back.
  if (!detail.fetchResponse) {
    waiting.box.replaceChildren(...waiting.typed)
    form.querySelector("[data-draft-writing]").hidden = true
    form.querySelector("[data-draft-lost]").hidden = false
  }
  waiting = null
  detail.formSubmission.submitter.focus()
})
