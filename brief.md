# Playcode brief, 2026-12-14 (main at cb4ba2d)

Current focus: none.

## 20 of 76 questions open ([preguntas](docs/stakeholder/preguntas.html))
**Easiest**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date: 1637 or 1660, one fact.
- [q72](docs/stakeholder/preguntas.html#q72) RoleCall link on translations: yes or no.
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or hide.
- [q13](docs/stakeholder/preguntas.html#q13) Who replaces Jodelle on 11 witnesses: one name.
- [q73](docs/stakeholder/preguntas.html#q73) Whose name follows "Edición digital para CANON 60": one name.

**Most important**
- [q76](docs/stakeholder/preguntas.html#q76) Last open point of PC-69 (several sources), the top "Next" item.
- [q66](docs/stakeholder/preguntas.html#q66) Unblocks PC-23: 45 prologues in 33 plays, then the files, a re-import and Generate.
- [q68](docs/stakeholder/preguntas.html#q68) Numbering section: the word before a cited number, corpus-wide.
- [q69](docs/stakeholder/preguntas.html#q69) Numbering section: recount 16 hand-numbered plays.
- [q55](docs/stakeholder/preguntas.html#q55) Relation kinds (q54-q56), the vocabulary PC-69's table needs.

## Round trip
- Table `ida-y-vuelta.html`: 1 part the source files hold that Playcode does not read yet, 3 FileMaker or planned parts not built.
- PC-19 original cast printed nowhere; waits on q28.
- PC-18 verse/prose "mixed" rule applied since 2026-11-09; q23 is answered, so the item's "question stays open" line looks stale.

## Top 3 features (clear to implement, checked in code)
1. **PC-41 Word importer reads `document.xml` with regexes.** A `<w:t>` split by `<w:tab/>`/`<w:br/>` loses text and `<w:tabs>` leaks into lines. `word_parser.ex:39-42`, `unescape_xml` at :27. Fix: parse with Saxy, or read through `WordLayout`.
2. **PC-42 Word import and kept paratexts collide in position.** Rows tie and sort by random id. `word_parser.ex:934-937` deletes only `origin: "word"` paratexts and inserts the draft's from 1. Fix: renumber the kept ones after the imported ones.
3. **PC-45 The import page writes each file twice.** The preview costs as much as the import (4.2 s against 4.1 s). `import_live.ex:93` calls `preview_import(path)`, whose `numbering/1` (`tei_import.ex:183`) writes the file in a rolled-back transaction. Fix: `numbering: false` on the page, or compute the rule from the parsed file.

Skipped: PC-69 (q76 open), PC-1 (waits on UV), PC-2 (choice of two fixes), PC-40 (fill or drop), PC-43 (asked of the owner).
**Stale in backlog:** none found. PC-2 still holds: `search.ex:108` indexes `InlineMarkup.plain`, which keeps Folio words.

## Speed win
- `catalogue.ex:542` (`with_all`, called by `Edition.load`, `edition.ex:50`): preloads `:statistic`, a JSON blob per play, and `Statistics.get_statistics/2` (`edition.ex:67`, `statistics.ex:31`) then reads `PlayStatistic` again.
- Change: have `Edition.load` skip `:statistic` (an option to `with_all`) and keep `edition.stats` as the only read.
- Gain: one query and one JSON decode less per play on every Generate. Small per play, over about 390 plays; time `Edition.load/1` on Hamlet before and after.
- Risk: low. The admin play page's `statistics_panel` still needs the preload, so default it on. Not checked whether other site code reads `play.statistic`.
