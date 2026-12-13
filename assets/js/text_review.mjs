// TextReview hook: the Text from Word page's review, kept in the browser until it is
// imported, and its keys.

export function typing(target) {
  if (target.closest("textarea, select")) return true
  return target.tagName === "INPUT" && !["file", "checkbox"].includes(target.type)
}

export function keyAction(event, open) {
  if (event.ctrlKey || event.metaKey || event.altKey || typing(event.target)) return null
  const key = event.key.toLowerCase()
  if (key === "n") return "next"
  if (event.key === "'") return "next_bookmark"
  if (!open) return null
  if (key === "m") return "bookmark"
  if (key === "e") return "stanza"
  if (key === "a") return "fill_stanza"
  if (key === "escape") return "close"
  if (key === "enter") return "fine"
  if (/^[0-9]$/.test(key)) return {kind: (Number(key) + 9) % 10}
  return null
}

// Rows off screen are drawn at an estimated height (content-visibility), so one scroll to a
// far line lands where the line was before the rows on the way took their real height.
export function scrollUntilStill(el, nextFrame = requestAnimationFrame, frames = 20, scroll = (el) => el.scrollIntoView({block: "nearest"})) {
  let last = null
  const step = (left, still) => {
    scroll(el)
    const top = el.getBoundingClientRect().top
    still = top === last ? still + 1 : 0
    if (still === 3 || left === 0) return
    last = top
    nextFrame(() => step(left - 1, still))
  }
  step(frames, 0)
}

// The page keeps one #text-editor and moves it from row to row, so a jump is an update.
// A heading to the top of the rows' box, scrolling the box alone: scrolling the page too put
// the bar under the admin header.
export function toTop(row) {
  const box = row.closest("#text-rows")
  box.scrollIntoView({block: "nearest"})
  box.scrollTop += row.getBoundingClientRect().top - box.getBoundingClientRect().top
}

export const TextEditor = {
  mounted() { this.show() },
  updated() { this.show() },
  show() {
    const row = this.el.closest("[id^=row-]")?.id
    if (row !== this.row) scrollUntilStill(this.el)
    this.row = row
  },
}

function stored(use) { try { return use() } catch (_error) { return null } }

export function takeOldReview(storage, play) {
  const unmarkedKey = `playcode.unmarked.${play}`
  const premarkedKey = `playcode.premarked.${play}`
  const unmarked = stored(() => JSON.parse(storage.getItem(unmarkedKey)))
  const premarked = stored(() => storage.getItem(premarkedKey))
  stored(() => { storage.removeItem(unmarkedKey); storage.removeItem(premarkedKey) })
  if (unmarked) return {restore: {...unmarked, format: "unmarked"}}
  if (premarked) return {paste: premarked}
  return null
}

export function saveFile({name, data}, doc = document) {
  const link = doc.createElement("a")
  link.href = `data:application/vnd.openxmlformats-officedocument.wordprocessingml.document;base64,${data}`
  link.download = name
  link.click()
}

export const TextReview = {
  mounted() {
    const play = this.el.dataset.play
    this.key = `playcode.text.${play}`
    this.kept = stored(() => JSON.parse(localStorage.getItem(this.key)))
    const old = stored(() => takeOldReview(localStorage, play))
    if (this.kept) this.pushEvent("restore", this.kept)
    else if (old?.restore) { this.keep(old.restore); this.pushEvent("restore", this.kept) }
    else if (old?.paste) this.pushEvent("paste", {text: old.paste})
    this.handleEvent("text:keep", (kept) => this.keep(kept))
    this.handleEvent("text:clear", () => stored(() => localStorage.removeItem(this.key)))
    this.handleEvent("text:download", (file) => saveFile(file))
    this.el.addEventListener("click", (event) => {
      const row = document.getElementById(event.target.closest("[data-goto]")?.dataset.goto)
      if (row) scrollUntilStill(row, requestAnimationFrame, 20, toTop)
    })
    this.onKey = (event) => this.keydown(event)
    document.addEventListener("keydown", this.onKey)
  },
  reconnected() { if (this.kept) this.pushEvent("restore", this.kept) },
  destroyed() { document.removeEventListener("keydown", this.onKey) },
  keep(kept) {
    this.kept = {...this.kept, ...kept}
    try { localStorage.setItem(this.key, JSON.stringify(this.kept)) }
    catch (_error) { this.pushEvent("not_kept", {}) }
  },
  keydown(event) {
    const open = document.getElementById("text-editor")?.closest("[id^=row-]")?.id.slice(4)
    const action = keyAction(event, open)
    const click = (selector) => document.querySelector(selector)?.click()
    if (action === "next") click("#text-next")
    else if (action === "next_bookmark") this.pushEvent("next_bookmark", {})
    else if (action === "bookmark") this.pushEvent("bookmark", {id: open})
    else if (action === "stanza") click("#text-stanza")
    else if (action === "fill_stanza") click("#text-fill")
    else if (action === "close") click("#text-close")
    else if (action === "fine") click("#text-fine")
    else if (action?.kind !== undefined) document.querySelectorAll("#text-editor [data-kind]")[action.kind]?.click()
    else return
    event.preventDefault()
  },
}
