# Text from Word: the tags in view, and a review that answers at once

**Goal:** the owner's notes on the Text from Word page (2026-11-29): the left pane shows each
line's tag, a change says what it did, the page states the file's format instead of offering
"Read as", "Go to" names scenes by act and number, and pressing a button no longer redraws the
whole play.

**Chosen from:** `tmp/review-page/mockup-tags.html`, option A (the tag beside each line).

**Measured before** (The Jew of Malta, 3,595 pieces, dev): a review spends 260–380 ms in
`PieceDraft.build`, everything else on the server under 5 ms; the page then reassigns the full
row list, so the browser re-walks all ~1,700 rows shown (about 1.9 s with every line shown).

## Tasks

1. **The file's format, stated.** The "Read as" buttons and the `read_as` event go; the bar says
   "Premarked: every line as you tagged it." with the tag count, or "No tags: Playcode tagged it
   with its rules." with the doubts to check. `TextFromWord.format/1` still decides.
2. **Go to by act and scene.** Each chip is named `I`, `I.1`, `I.2`, `II.1`… counted from the
   pieces (acts in Roman, scenes in order within their act); a heading before the first act
   keeps its words.
3. **The tag beside each line.** The left pane shows each piece as `Piece.tag/1` in a chip and
   its words as typed, a doubt as `?` plus the tag; front matter has no chip. After a choice the
   bar says what changed: line, old and new kind, and how many verse numbers moved; the rows it
   changed flash.
4. **A premarked file is not folded.** Folding is for doubts; a premarked file starts with every
   line shown.
5. **A review sends only the rows it changed.** The rows are a stream; a review inserts the rows
   whose attributes changed, and resets the stream only when the rows shown change (fold,
   bookmark, pane). A piece reviewed stays shown, so a review does not refold the play.
   Measure after; if `PieceDraft.build` still makes a press feel slow, move it to `start_async`
   (the chip changes at once, numbers and warnings follow).

Each task: failing test first through `PlayTextLive` (`live/2`, `render_click/2`), seen red with
`bin/bites`, then the code, then refactor; `mix precommit` and `node --test` green at the end.
