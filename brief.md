# Playcode daily brief, 2027-01-01 (c0abf41)

## Questions: 25 of 87 open
Focus: none.
**Easiest 5**
- [q54](docs/stakeholder/preguntas.html#q54) English names of relation kinds: correct a list we drafted.
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date, 1637 or 1660: one fact.
- [q73](docs/stakeholder/preguntas.html#q73) Whose name after "Edición digital para CANON 60": one name.
- [q72](docs/stakeholder/preguntas.html#q72) Link translations to the original's RoleCall chart: yes/no.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast's actors: yes/no.

**Most important 5**
- [q66](docs/stakeholder/preguntas.html#q66) Confirm 45 prologues on the wrong side (33 plays): unblocks C1/PC-23.
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: unblocks numbering, every play page.
- [q69](docs/stakeholder/preguntas.html#q69) Recount 16 hand-numbered plays: closes the numbering section.
- [q14](docs/stakeholder/preguntas.html#q14) Two Pyrame et Thisbé editions, three plays with no text: corpus content.
- [q87](docs/stakeholder/preguntas.html#q87) Who writes ~100 source sigla: the analytic sheet (q82, q83, q85, q86) needs them.

## Round trip
- PC-18: where verse and prose ends (q23 follow-up); 61 plays "mixed" by our proposal, corpus copies still say `verso`.
- PC-19: original cast (`characters.actor`) is in the file but printed nowhere; waits on q28.
- ida-y-vuelta.html has no cell short of "yes" outside these two; none new.

## Top 3 features (clear to implement, verified in code)
1. **PC-41 Word importer reads `document.xml` with regexes**: `<w:t>` text split by `<w:tab/>`/`<w:br/>` is lost, entities decoded by hand, no numeric ones. `lib/playcode/import/word_parser.ex:27,39-42` (still `Regex.scan` + `unescape_xml`). Fix: parse with Saxy SimpleForm as `TeiParser` does.
2. **PC-45 Admin import writes each file twice**: preview's `numbering/1` imports in a rolled-back transaction, then the import runs (4.2 s vs 4.1 s). `lib/playcode_web/live/admin/import_live.ex:93` (default `numbering: true`); `lib/playcode/import/tei_import.ex:142,183`. Fix: `numbering: false` in the preview, show the rule after the import.
3. **PC-54 A shared line's lead carries no note numbers**: a part after a noted one starts up to ~28px short. `lib/playcode/play_content/split_verses.ex:71` (lead is plain `content` joined). Fix: print the markers as a plain `<sup>`, no id or link, in each renderer.

Stale in backlog: none found among the items read (PC-40's fill-or-drop and PC-2's either/or are choices, so skipped).

## Speed win
- `lib/playcode/export/static_site/records.ex:78-98`: `performances/2` and `places/2` rebuild `names_around`/`Places.ancestors` for the same place for every play and every performance.
- Change: build a `place_id => names` map once in `entries/2` from the gazetteer and look it up.
- Gain: unmeasured, likely small (ancestor walks over ~400 plays' performances and places, once per build, and the catalogue is rewritten on every build); measure with `:timer.tc(fn -> Records.entries(plays, roots) end)`.
- Risk: low, same output; different place from the last brief (`edition.ex`/`inline_markup.ex`).
