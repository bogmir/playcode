# Playcode daily brief, 2026-12-21 (cb4ba2d, main)
Current focus: none.

## 20 of 76 questions open
**Easiest** (a choice or one fact):
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show them? Yes/no.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast's actors? Yes/no (PC-19).
- [q34](docs/stakeholder/preguntas.html#q34) Are the two epilogues (0503, 0662) part of the play? Yes/no.
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date, 1637 or 1660: one fact, blocks PC-69.
- [q70](docs/stakeholder/preguntas.html#q70) Which genders a character may have: a short list (RoleCall uses 3).

**Most important:**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date: the one open point of PC-69, the priority item.
- [q66](docs/stakeholder/preguntas.html#q66) Confirm 45 prologues on the wrong side (33 plays): unblocks PC-23, the corpus files.
- [q68](docs/stakeholder/preguntas.html#q68)/[q69](docs/stakeholder/preguntas.html#q69) Citation word and recount of 16 hand-numbered plays: unblock the Numbering section.
- [q53](docs/stakeholder/preguntas.html#q53)-[q56](docs/stakeholder/preguntas.html#q56) Relation kinds, English names, transform/imitate: needed for PC-26 after PC-69.
- [q14](docs/stakeholder/preguntas.html#q14) Which editions of Pyrame et Thisbé, and the three plays with no text, to keep: corpus-wide.

## Round trip
- PC-18: where "mixed" verse/prose ends (q23 follow-up); 61 plays' files still say `verso`.
- PC-19: original cast is stored and exported but printed nowhere (ida-y-vuelta "No", q28).
- Not in the file or on the site: revision history (307 files), source of the digital text (152 plays), bibliography, places and performances not on the static site.
- Still "Partly": HTML typed into the text (4 plays still show it as text). Genre and the places map are not imported.

## Top 3 features (clear to implement, verified in code)
1. **PC-41 Word importer reads `document.xml` with regexes**: a `<w:t>` split by `<w:tab/>`/`<w:br/>` loses text, and `<w:tabs>` settings leak into the text. `lib/playcode/import/word_parser.ex:39-43` (`Regex.scan`), `unescape_xml` at :27. Fix: parse with Saxy as `TeiParser` does.
2. **PC-45 The admin import page writes each file twice**: the preview settles numbering by a rolled-back write, so the preview costs as much as the import (4.2 s against 4.1 s). `lib/playcode_web/live/admin/import_live.ex:93` calls `preview_import(path)`; `tei_import.ex:142` settles by default. Fix: `numbering: false` on the page and show the rule after the import (the option exists).
3. **PC-42 A Word import's rows collide in position with kept paratexts**: it deletes only `origin "word"` paratexts and inserts new ones from 1, so a hand-typed paratext shares a position and the order falls to a random id. `word_parser.ex:934-938`. Fix: renumber the kept paratexts after the imported ones.

Skipped: PC-2 (choice between two fixes), PC-40 (fill or drop), PC-43 (asked of the owner), PC-3 (decision noted).
Stale in backlog: none found among those read.

## Speed win
`lib/playcode_web/live/play_show_live.ex:33`: mount loads the content (`load_play_content`, :32), then calls `Statistics.get_statistics(play.id)` with no `divisions`. A stale row (after every edit) loads the whole play again in `statistics.ex:50`, which already accepts `divisions` (:28). Pass `divisions`; the same in `admin/play_detail_live.ex:26`.
Gain: on a stale play, about 13 queries and the tree build saved per mount, and mount runs twice (dead and live render). Measure with `:timer.tc` on mount for Hamlet after touching a line. Risk: `divisions` loaded with variants leave notes out, which no figure reads (the comment says so). Differs from the previous brief (play_content.ex).
