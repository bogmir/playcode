# Playcode daily brief, 2026-12-16 (cb4ba2d)
Current focus: none.

## 20 of 76 questions open ([preguntas](docs/stakeholder/preguntas.html))
Easiest:
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: 1637 or 1660, one fact
- [q73](docs/stakeholder/preguntas.html#q73) Name after "Edición digital para CANON 60": one name
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: yes/no
- [q34](docs/stakeholder/preguntas.html#q34) Are The Rover's epilogues part of the play: yes/no
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast to readers: yes/no
Most important:
- [q69](docs/stakeholder/preguntas.html#q69) Count 16 hand-numbered plays again: unblocks PC-24, PC-25
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: unblocks PC-23 (C1)
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: Le Cid is the PC-69 priority case
- [q54](docs/stakeholder/preguntas.html#q54)/[q55](docs/stakeholder/preguntas.html#q55)/[q56](docs/stakeholder/preguntas.html#q56) Relation kinds: names and flags for PC-69's relations table
- [q28](docs/stakeholder/preguntas.html#q28) Original cast: PC-19 prints nothing until answered

## Round trip (docs/backlog.md, ida-y-vuelta.html)
- PC-18 verse/prose/mixed: 61 plays "mixed" by our rule; q23 follow-up still open
- Cells short of "yes": the original cast (q28), who digitized the text and the revision history are "No" on the downloads, play page and site
- Not yet: genre (82 plays in FileMaker), places named in the text and the map, where each act or scene is set
- HTML typed into the text (PC-34, 1,211 fragments in 7 plays) is "Partly" everywhere

## Top 3 features (clear to implement, verified in code)
1. **PC-41 Word importer reads document.xml with regexes**: a `<w:t>` split by `<w:tab/>` or `<w:br/>` loses text, and numeric entities stay undecoded. `lib/playcode/import/word_parser.ex:39-42` (`Regex.scan` on `<w:p>`/`<w:t>`), `:27` (`unescape_xml`). Fix: parse with Saxy, or read through `WordLayout`, as Text from Word does.
2. **PC-3 The cast list's note loses the tabs that align its two columns**: the note's whitespace collapses to one space. `lib/playcode/import/tei_parser.ex:2142` (`\t` replaced by " "). Fix: keep tabs and drop only the empty `<p>`s. Check `docs/tei-mapping.md` first, since it is a parser change.
3. **PC-42 A Word import's rows collide in position with kept paratexts**: two items at one position order by random id. `lib/playcode/import/word_draft.ex:34` (`first_act_position = if cast_list, do: 2, else: 1`) and `:257` (`position: 1`). Fix: renumber the kept paratexts after the imported rows, or the reverse (the backlog states both and picks neither; the owner can choose).
Checked and skipped: PC-2, PC-40, PC-45 (each offers a choice of fixes, so none is ready to build). PC-40 is still true (`import_live.ex:172`, `validation_warnings = []`). PC-37 is a corpus edit, not code.
Stale in backlog: none found.

## Speed win
- `lib/playcode/export/static_site/components.ex:576` and `:630` (also `records.ex:21`): `Places.gazetteer/0` (`places.ex:256`) loads every place plus its names and preloads once per play that has performances or place links.
- Change: a `gazetteer(place_ids)` that loads only the play's places and their containers; or build the gazetteer once per Generate and pass it in through the `site` assigns.
- Gain: about 100+ plays with places, each reading the whole table, so thousands of rows and a preload query pair per play, a bigger share on the shared CPU. Measure with `:timer.tc(&Places.gazetteer/0)` times the plays with place links, or Generate under `mix profile.tprof`. Unmeasured guess.
- Risk: `place_line` walks parents, so the narrower load must include ancestors; the once-per-build variant is safer, but `Fingerprint` must keep tracking `Place`.
