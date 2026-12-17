# Playcode brief, 2026-12-17 (cb4ba2d)

Current focus: none.

## 20 of 76 questions open ([preguntas](docs/stakeholder/preguntas.html))
**Easiest**
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or not, yes/no.
- [q13](docs/stakeholder/preguntas.html#q13) Jodelle attribution on 11 witnesses: one name to give.
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date, 1637 or 1660: one fact.
- [q70](docs/stakeholder/preguntas.html#q70) Which genders a character may have: a short list to pick.
- [q54](docs/stakeholder/preguntas.html#q54) English names for the relation kinds: a table to correct.

**Most important**
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side (45 texts, 33 plays): unblocks PC-23.
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date: PC-69 (several sources per play) is the lead researcher's priority.
- [q55](docs/stakeholder/preguntas.html#q55)/[q56](docs/stakeholder/preguntas.html#q56)/[q54](docs/stakeholder/preguntas.html#q54) Relation kinds: fix the shape of the PC-69 relations table.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast to readers: closes PC-19.
- [q68](docs/stakeholder/preguntas.html#q68)/[q69](docs/stakeholder/preguntas.html#q69) Numbering words and recount of 16 plays: corpus-wide, the Numbering section waits on them.

## Round trip
- PC-18: verse/mixed/prose threshold (`Play.@verse_share`) waits on question 23; 61 corpus files still say `verso`.
- PC-19: `characters.actor` is exported and edited but printed nowhere (q28).
- ida-y-vuelta cells short of "yes": not re-read today; the backlog items above are the known ones.

## Top 3 features (verified in code)
1. **PC-41 Word importer reads `document.xml` with regexes**: text split by `<w:tab/>`/`<w:br/>` is lost, only 5 entities decoded, `<w:tabs>` leaks into text. `lib/playcode/import/word_parser.ex:39-42`, `:27`. Fix: parse with Saxy as `TeiParser` does.
2. **PC-45 Admin import page writes each file twice**: preview writes the file in a rolled-back transaction to settle numbering, then the import writes it again (4.2 s vs 4.1 s). `lib/playcode_web/live/admin/import_live.ex:93`, `tei_import.ex:142`. Fix: show the numbering after import or compute it from the parsed file (owner picks which).
3. **PC-40 Import results' warnings column is dead**: `validation_warnings = []` always. `lib/playcode_web/live/admin/import_live.ex:172`. Fix: fill from `TeiValidator` or drop the column (owner picks which).
Note: 2 and 3 each have a two-way choice, but both are internal, no outside answer needed. Skipped as waiting or underspecified: PC-2 (choice), PC-39 (`stage@n` still dropped, tei_parser.ex:1863, but no storage decided), PC-43 (asked of owner).

Stale in backlog: none found among the items checked.

## Speed win
- `lib/playcode/export/static_site/search.ex:132-149`: the per-play index is built with `flat_map` into one tuple per (word, line), then two `Enum.group_by` passes.
- Change: one `Enum.reduce` into a map shard => word => postings (prepend, reverse once), no intermediate list or second regroup; also make `entry.stage_only` a MapSet.
- Gain: fewer allocations on the biggest plays (hundreds of thousands of postings), perhaps 20-40% of index time, unmeasured; measure with `:timer.tc` around `Search` for EMOTHE0010 before and after.
- Risk: output must stay byte-identical (posting and shard order); `static_site_test.exs` and the search fixtures cover it. Previous brief's pick (gazetteer per play) is a different place.
