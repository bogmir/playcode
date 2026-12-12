# Playcode daily brief, 2026-12-12 (d30bb49)

Current focus: none.

## Questions: 21 of 76 questions open
**5 easiest** (one fact or a pick):
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date, 1637 or 1660: one fact; the open point of PC-69
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or not, yes/no
- [q13](docs/stakeholder/preguntas.html#q13) Who replaces Jodelle on 11 witnesses: one name
- [q73](docs/stakeholder/preguntas.html#q73) Whose name after "Edición digital para CANON 60": a name
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast's actors: yes/no (PC-19)

**5 most important**:
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date: unblocks the priority item PC-69
- [q66](docs/stakeholder/preguntas.html#q66) 45 prologues on the wrong side in 33 plays: unblocks PC-23
- [q68](docs/stakeholder/preguntas.html#q68) / [q69](docs/stakeholder/preguntas.html#q69) Citation word, recount of 16 hand-numbered plays: PC-24, Numbering section
- [q75](docs/stakeholder/preguntas.html#q75) Indent every stanza's first verse: 15,785 verses in 62 files, touches PC-70
- [q54](docs/stakeholder/preguntas.html#q54)-[q56](docs/stakeholder/preguntas.html#q56) Relation kinds in English, adaptation kinds: schema of PC-69/PC-26

## Round trip
- PC-70 indented verse: `rend` is already kept both ways; missing are `{m}` in Word and a checkbox in the Content tab
- PC-18 "mixed" verse/prose label: 61 corpus copies still say `verso`; waits on q23
- PC-19 original cast actors: stored and edited, printed nowhere (q28)
- ida-y-vuelta: cells short of "yes" are "Partly" in Read from TEI (note 7) and "No" in Downloads (notes 18, 20, 21, 28)

## Top 3 features, clear to implement
1. **PC-70 Stanza's first verse indented, from Word and the editor** - a stanza from Word is never indented and the Content tab offers `rend` only as free text; `lib/playcode_web/live/admin/content_editor/content.ex:693` (no `rend` in `word_parser.ex`). Fix: `{m}` sets `rend="indent"`, checkbox on verse lines, indented lines marked in the list.
2. **PC-45 Import page writes each file twice** - the preview imports in a rolled-back transaction as costly as the import (4.2 s vs 4.1 s); `lib/playcode_web/live/admin/import_live.ex:93`. Fix: `preview_import(path, numbering: false)`, as the sweep does.
3. **PC-40 Dead validation-warnings column** - the results table's warnings are always empty; `import_live.ex:172` sets `validation_warnings = []`. Fix: fill from `TeiValidator` or drop the column.

Stale in backlog: none found (PC-70's TeiParser/TeiXml claim was already corrected at d30bb49). Unchecked: PC-2, PC-41 (regex `<w:t>` at `word_parser.ex:39-41`, still there, was listed yesterday).

## Speed win
- `lib/playcode/catalogue.ex:560-569` (`preload_record`, used by `static_site/records.ex:22`): loads every character row whole, and performance casts with their actors, for every play.
- Change: records.ex reads only `c.name` and `is_hidden` (`records.ex:111-112`), so preload characters with a `select` of those columns, or filter hidden ones in the query.
- Gain: fewer and lighter rows over ~394 plays (descriptions are long text); likely small, so measure with `:timer.tc` around `Records` build in `mix playcode.export.site`.
- Risk: `preload_record` has other callers; add a separate narrower preload for the catalogue, not change the shared one. Not checked against the history/backlog beyond a grep.
