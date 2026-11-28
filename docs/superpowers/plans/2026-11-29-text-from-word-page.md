# Text from Word Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One page, `/admin/plays/:id/text`, that reads a play's .docx premarked or unmarked into one list of pieces, reviews them beside the play as it would print, and imports.

**Architecture:** `UnmarkedText` gains a premarked reader (`tagged/1`) and line-preserving `premarked_lines/1`; a new pure `PieceDraft` maps `WordParser.draft/2` back to pieces (warnings, errors, numbers, leads). `PlayTextLive` replaces both LiveViews; one colocated hook keeps the review in the browser.

**Tech Stack:** Elixir, Phoenix LiveView 1.1 (colocated hooks), Tailwind/daisyUI.

**Spec:** `docs/superpowers/specs/2026-11-29-text-from-word-page.md` (brief: `tmp/prompts/text-from-word-page.md` in the main checkout).

## Global Constraints

- Executed natively in this session (the owner minds token cost; the tasks share one page).
- Every task: failing test through the route first, see it fail, smallest code, green, refactor while green, `bin/bites` on each new test, `mix precommit` before the commit.
- No new data: no migration, no column; the complete-copy rule is untouched.
- Every string through gettext; `mix gettext.extract --merge`, check every fuzzy entry.
- Comments only go down (`test/comment_ratchet_test.exs`); the new LiveView starts with the old pages' comment budget at most.
- Leave `UnmarkedText.propose/1`'s shape alone (a parallel branch adds a `language` argument): only add `source: :rules` to the map it merges.
- Commit with `git branch --show-current` in the same command; no attribution; no push, no merge.

## Review Focus

1. A premarked file read back must import exactly what the premarked page imported: the round-trip test in Task 1 over the ejercicio .docx and the premarked page's `@every_kind` lines.
2. An untagged line left untagged must still be imported as unrecognised, not given the rules' tag: Task 2 test "an untagged line stays untagged until reviewed".
3. Old browser keys (`playcode.premarked.<id>`, `playcode.unmarked.<id>`) must not be lost: Task 3 `restore_old` tests for both shapes.
4. A malformed restore (paragraphs, corrections, bookmarks, format) changes nothing: Task 3 and Task 6 extend the unmarked page's malformed-restore test.
5. The Jew of Malta must stay responsive: Task 6 measures the diff after a review with and without folding.

---

## Stage 1: one route, one upload, pieces from a premarked file, warnings as rows, import

### Task 1: pieces from a premarked text, and back

**Files:** Modify `lib/playcode/import/unmarked_text.ex`, `lib/playcode/import/word_parser.ex` (make the segment split public), `lib/playcode/import/word_layout.ex`; Test `test/playcode/import/unmarked_text_test.exs`.

**Interfaces – Produces:**
- `WordParser.segments(line :: String.t()) :: [{tag :: String.t() | nil, text :: String.t()}]` – the line's segments in order, `tag` as typed (`"v"`, `"TF"`) or `nil` for text with no tag, unknown tags staying in the text.
- `WordLayout.paragraphs_from_text(text) :: [paragraph]` – one plain run per line.
- `UnmarkedText.text(paragraph) :: String.t()` – runs joined, `\t`/`\n` as spaces.
- `UnmarkedText.format(paragraphs) :: {:premarked | :unmarked, tag_count}`.
- `UnmarkedText.tagged(paragraphs) :: [piece]` – `source: :tag | :untagged`, kinds from tags (`:stanza` for `{M}`).
- `UnmarkedText.read(format, paragraphs) :: [piece]` – `propose/1` or `tagged/1`.
- `UnmarkedText.premarked_lines(pieces) :: [{String.t(), [piece_id]}]`; `premarked/1` joins its texts.
- `review/3` on an `:untagged` piece sets `source: :tag`.

- [ ] Tests: `tagged/1` gives `{P}FEBO {v}Uno.` two pieces (speaker, v, `source: :tag`, `sure: true`); `Nota {p}FEBO` an `:untagged` piece "Nota" then a speaker; `{v}((Dos))` one aside verse "Dos"; `{m}` a `:stanza` piece. Round trip: for the ejercicio .docx's paragraphs and for `@every_kind`, `WordParser.draft(paragraphs_from_text(premarked(tagged(ps))))` equals the draft of the original text (`divisions`, `warnings`). `format/1` says `{:unmarked, 0}` for the Malta scene and `{:premarked, 3}` for three tags. Reviewing an untagged piece writes its tag.
- [ ] Run, see them fail; implement; green; refactor; commit.

### Task 2: the draft beside the pieces

**Files:** Create `lib/playcode/import/piece_draft.ex`; Test through Task 3's page (internal test only for the mapping rules that the page cannot isolate cheaply: `test/playcode/import/piece_draft_test.exs`).

**Interfaces – Produces:** `PieceDraft.build(pieces, play) :: %{draft: draft | nil, warnings: %{id => [kind]}, errors: %{id => [kind]}, numbers: %{id => integer}, leads: %{id => %{lead, indent}}}` (`draft: nil` for an empty text); `PieceDraft.open_warning?(result, piece)`.

- [ ] Tests: `{p}RICARDO {tf}¿No lo ves?` puts `:part_without_initial` on the TF piece; an untagged line gets `:untagged` on its piece; `{v}Uno <stage>dos.` an error; numbers 1, 2 on two verses and the TI/TF pair counting once, the TF with a lead.
- [ ] Fail, implement, green, refactor, commit.

### Task 3: the page

**Files:** Create `lib/playcode_web/live/admin/play_text_live.ex`, `test/playcode_web/live/admin/play_text_live_test.exs`; Modify router, `layouts.ex` (`:text` tab folds the sidebar), `play_detail_live.ex` (one link), `authorization_test.exs`, `accessibility_test.exs`; Delete both old LiveViews and tests, `assets/js/premarked.mjs`, `test/js/premarked.test.mjs`, the `PremarkedText` hook in `app.js`, the `premarked-*` CSS that only they use.

Moves every test of the two old files to the new route (ids `text-upload`, `text-paste`, `text-summary`, `text-rows`, `text-editor`, `text-next`, `text-import`, `text-read-as`), keeping each assertion's meaning; deletes only tests whose subject is gone (the text box left to the browser: no text box; the hand-over: no second page; the "premarked:fill" push).

- [ ] Tests (new): an unmarked .docx says "No tags found" and offers Premarked; a premarked one says "3 tags found" and its pieces carry no doubt; switching the reading reads the file again; an untagged line in a premarked file is a warning row, opened in the editor with the rules' kind, and choosing a kind removes the warning; a final part with no initial offers "Make … the initial part", which clears it; `/premarked` and `/unmarked` redirect to `/text`; import from an unmarked review writes the "review" entry then imports; old storage keys restore (`restore_old` events) once.
- [ ] Fail, implement, green, refactor, `bin/bites`, precommit, screenshots, commit.

## Stage 2: aligned rows and the Reading view

### Task 4: one grid, Reading view, narrow tabs

- [ ] Tests: each row `#row-<id>` holds the piece and its reading cell; a verse's reading cell shows its number from the draft; a final part shows its lead in `.ghost`; after reviewing a TI/TF pair the numbers below drop by one; `?pane=reading` (narrow) shows the reading column only.
- [ ] Fail, implement, green, refactor, bites, precommit, screenshots, commit.

## Stage 3: Go to, bookmarks, folding

### Task 5: Go to and bookmarks

- [ ] Tests: a chip per act and scene with its open count; correcting a heading's kind moves the chips; `bookmark` toggles a ★ and pushes it to keep; `next_bookmark` opens the next; restore keeps valid bookmarks and drops ones whose text changed.

### Task 6: folding and the Malta measurement

- [ ] Tests: in a scene of 30 quiet verses with one doubt, 2 context rows each side and one fold "… N lines with no doubt"; clicking it unfolds; Next into a fold unfolds its target; "Show every line" shows all.
- [ ] Measure on EMOTHE0695.docx: `render(lv)` size and the diff size after `choose`, three runs, folded and unfolded.

## Stage 4: the Original tab

### Task 7: align with the original and score it

- [ ] Tests: a translation play with `parent_play_id` gets an Original tab; a stage direction lines up with the original's; a speech shows its first line and "(n lines)"; a row of another kind shows the original's kind as a hint; a play with no original has no tab.
- [ ] Score on Le Juif de Malte against The Jew of Malta (`tmp/guessing/` sets `juif`, `EMOTHE0695`): rows whose proposed kind the truth corrects and the hint flags (caught) against hints on rows the truth confirms (false alarms).

## Finish

- [ ] `CONTEXT.md` (Text from Word), `docs/architecture.md` (route, files), `docs/backlog.md`, `docs/history.md`; report per stage.
