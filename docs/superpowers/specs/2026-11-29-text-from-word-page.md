# Text from Word: one page for premarked and unmarked files

The brief is `tmp/prompts/text-from-word-page.md` (its eleven decisions are settled); the screen
is `tmp/review-page/mockup.html`, states 1 to 4. This spec says how it is built.

## The page

`/admin/plays/:id/text`, `PlaycodeWeb.Admin.PlayTextLive`, title "Text from Word", in the same
`live_session` and pipeline as the two pages it replaces (`:active` in `authorization_test.exs`).
`/admin/plays/:id/premarked` and `/unmarked` redirect to it (two `redirect/3` lines in the
router, so they leave the persona table). A complete play is sent back to its page.
`PlayPremarkedLive`, `PlayUnmarkedLive`, the `PremarkedText` hook, `assets/js/premarked.mjs` and
its node test go; the play page keeps one link.

## One reading of the file

The upload is the existing `.docx` one, read by `WordLayout.paragraphs/1` for both kinds. A pasted
text (a `<details>` "or paste the text" in the upload card) becomes the same paragraphs, one run
each (`WordLayout.paragraphs_from_text/1`). The browser keeps these paragraphs and the
corrections, as the unmarked page does today.

`UnmarkedText.format(paragraphs)` counts `WordParser`'s tags in the paragraphs' text: none means
`:unmarked`, any means `:premarked`. The page says how it read the file and offers the other
reading; switching reads the same paragraphs again and keeps the corrections whose piece is
unchanged (`restore/3`'s rule).

A paragraph's premarked text is its runs' text, tabs and breaks as spaces (`WordParser.paragraphs`
drops both; a tab between a tag's text and the next tag is trimmed away either way).

## One list of pieces

A piece keeps today's fields and gains `source`:

- `:rules` – proposed by `LayoutGuesser` (an unmarked file); `propose/1` sets it.
- `:tag` – a tagged segment of a premarked file: the tag's kind, `sure: true`, no reasons.
- `:untagged` – text of a premarked file with no tag (a whole line, or the text before a line's
  first tag): its kind is the rules' proposal for that paragraph's first piece, `sure: true`
  (a doubt is the rules'; what is wrong here the draft says as a warning). Reviewing it, with a
  kind or "It is fine", tags it (`:tag`).

`UnmarkedText.tagged(paragraphs)` reads a premarked file: each paragraph split as `WordParser`
splits it (`WordParser.segments/1`, made public, tags kept as typed), each segment a piece. A
segment's text wholly inside `((…))` is an aside piece with the parentheses taken off, so the
editor's "said aside" works on it; any other `((…))` stays in the text. `{M}` (a stanza) has no
kind in the review: it is kept as an `:untagged`-like piece of its own kind `:stanza`, written back
as `{M}`, never offered in the editor. Front matter is what comes before the first heading, as for
an unmarked file.

`premarked_lines(pieces)` is the text the import reads, line by line, each line with the ids of
the pieces it holds; `premarked/1` joins it. For pieces from the rules it is today's text. For a
premarked file every paragraph stays a line, in order: its pieces each written `{TAG}words`, or
bare while `:untagged`. Round trip: for a premarked text with no warnings, `WordParser` reads
`premarked(tagged(paragraphs))` to the same draft as the paragraphs themselves (tested on the
premarked page's fixtures and the corpus-like Word files).

## The draft beside the pieces

`Playcode.Import.PieceDraft.build(pieces, play)` builds `WordParser.draft/2` from
`premarked_lines/1` and maps it back to pieces:

- warnings and errors: each `%{line, kind}` to the piece of that line its kind is about (an
  untagged piece for `:untagged`, `:unknown_tag`, `:dropped_text`; the first middle or final
  part for `:part_without_initial`; the initial part for `:initial_unfinished`; the scene
  heading for `:empty_scene`; the verse or prose for `:speaker_as_words` and
  `:unclosed_aside`), else the line's first piece;
- verse numbers and split-verse leads: the draft's verse lines of each line, in order, zipped
  with that line's verse pieces (`SplitVerses.leads/1` for the leads).

A warning is open while the draft has it and its piece is not reviewed; the import stays refused
while the draft has errors. The summary counts the draft's acts, scenes, verses and speeches by
speaker (the premarked page's), the doubts, the open warnings and the reviewed pieces.

The warning editor offers one fix where there is one: a final or middle part with no initial
part, whose line before is a whole verse, offers "Make "…" the initial part" (that piece becomes
`:vi`, reviewed).

## The screen

One grid (`grid-cols-[1.5rem_minmax(0,1fr)_minmax(0,1fr)]`), one row per piece: the bookmark
gutter, the piece (kind tag and text, as the unmarked page draws it), the right pane. The editor
opens in a row of its own across both panes. Below `lg`, one column, with Review / Reading view /
Original as tabs (a server assign; the hidden panes are not rendered), opening on Review; at
`lg` the Review pane is always there and the right pane shows the Reading view.

- **Reading view**: each row printed as the play page prints it (heading, speaker in small
  caps, verse with its number and a split part's lead in `.ghost`, prose, stage direction in
  italics), from the piece's own text and the draft's number and lead. An untagged line still
  untagged prints "no tag: stored as unrecognised".
- **Original** (stage 4): only for a play whose `parent_play_id` names its original.
- **Go to** (stage 3): a chip per act and scene heading with its open doubts and warnings; a
  click opens the heading. Next (N) walks doubts, open warnings and errors. The brief's sticky
  bar: the rows scroll in a box of their own, so a bar stuck over the page would cover the
  box's top; instead the section is as tall as the window, the bar on top and the box taking
  the rest, so the two are in view together (measured at 1400×1000 and 400×800).
- **Bookmarks** (stage 3): the ★ gutter and `M` toggle, `'` opens the next, a menu lists them
  with their act, scene and first words.
  The browser keeps them with the review (`bookmarks: [{id, text}]`), checked on restore like a
  correction.
- **Folding** (stage 3): a run of quiet rows (no doubt, no open warning, no error, no bookmark,
  not open, not a heading) of 12 or more, two rows of context left at each end, folds into
  one row "… 44 lines with no doubt"; a click unfolds it, and Go to, Next and a bookmark unfold
  their target. "Show every line", not in the brief, turns folding off for reading the play
  through: a premarked file with nothing to look at is otherwise folded down to its headings.

## Storage

The hook (`assets/js/text_review.mjs`, under `node --test` with its keys) keeps
`playcode.text.<id>`: `{format, paragraphs, corrections, bookmarks}`; a new file starts with no
corrections and no bookmarks. On mount it restores it, or, once, an old `playcode.unmarked.<id>`
(paragraphs and corrections, read as unmarked) or `playcode.premarked.<id>` (a text, read as
pasted); the old keys are removed on every mount, whatever the new key holds. Import clears the
key. `/unmarked`'s redirect and key stay, as the brief asks, for a browser that used the unmarked
page before it merged.

## Import

"Import and replace the text" runs `WordParser.import_content/2` on `premarked_lines/1`'s text,
as the premarked page did, and for an unmarked file, once the import succeeds, writes the
"review" entry the unmarked page wrote at hand-over. The premarked page wrote no activity log entry for its import, so none
is added (the brief assumed one: asked in the report).

## Not built

- Speakers matched through the cast lists in the Original tab (the mockup's note): names are shown,
  not matched, as the brief says.
- The Original tab's disagreement as a doubt: measured first (stage 4).

## Found on the way

- daisyUI's `rootscrolllock` is excluded in `app.css`, on every page: its
  `:root:has(.drawer:not([class*="drawer-open"]) …)` made Chrome restyle the whole document on
  any class change, 150 ms per click on a 3,600-row text. The one thing it gave the admin, the
  modal's scroll lock, is kept as `:root:has(.modal-open) { overflow: hidden }`.
