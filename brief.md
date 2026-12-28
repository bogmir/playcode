# Playcode daily brief, 2026-12-28 (c0abf41)

Current focus: none.

## 25 of 87 questions open
**5 easiest** (links: docs/stakeholder/preguntas.html#qN)
- [q54](docs/stakeholder/preguntas.html#q54) English names of relation kinds: the team only corrects our list.
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date, 1637 or 1660: one fact.
- [q70](docs/stakeholder/preguntas.html#q70) Character genders: pick from a short list.
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: one word.
- [q73](docs/stakeholder/preguntas.html#q73) Who is named after "Edición digital para CANON 60": one name.

**5 most important**
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays; PC-23 waits on it.
- [q55](docs/stakeholder/preguntas.html#q55)/[q56](docs/stakeholder/preguntas.html#q56) Adaptation kinds: shape PC-69 (several sources, the priority item).
- [q53](docs/stakeholder/preguntas.html#q53) Which "version" plays are originals: PC-69 data.
- [q82](docs/stakeholder/preguntas.html#q82) Where the ficha analítica goes in the TEI: touches the export and the round trip.
- [q14](docs/stakeholder/preguntas.html#q14) Which plays to keep (two editions, three with no text): corpus-wide.

## Round trip
- PC-18 verse/prose "mixed" label (q23 open): the corpus files still say `verso` for 61 plays.
- PC-19 original cast (q28): `characters.actor` is stored and exported, printed nowhere.
- Not re-checked cell by cell against ida-y-vuelta.html; backlog read only.

## Top 3 features (clear to implement)
1. **PC-45 Import page writes each file twice**: `import_live.ex:93` calls `preview_import(path)` with numbering on, so `tei_import.ex:183` writes the whole file in a rolled-back transaction (4.2 s against 4.1 s). Fix: `numbering: false` there, show the rule after the import (the page prints it at `import_live.ex:336`).
2. **PC-41 Word importer reads document.xml with regexes**: `word_parser.ex:39-42` scans `<w:p>`/`<w:t>` by regex and `unescape_xml/1` (line 27) misses numeric entities; text split by `<w:tab/>` is lost. Fix: Saxy, or read through `WordLayout`.
3. **PC-40 Import warnings never filled**: `import_live.ex:172` sets `validation_warnings = []`, so the warnings column is dead. Fix: fill from `TeiValidator` or drop the column (the item offers both; the owner chooses).
Not verified this run (budget): PC-42, PC-13, PC-3.
Stale in backlog: none found.

## Speed win
- `lib/playcode/export/static_site/edition.ex:50` calls `Catalogue.get_play_with_all!/1`, whose `with_all` (`catalogue.ex:540`) preloads parent play, derived plays and places with names for each play written.
- Change: if the edition pages print none of those, preload only editors, sources, witnesses and paratexts there. Not checked: whether `edition.ex` reads them.
- Gain: about 5 queries per play, a few hundred on a full Generate. Small next to the ~0.5 s each play takes. Measure with Ecto telemetry query counts on one Generate.
- Risk: a page that does read them would hit `NotLoaded`. Confirm first. (The five catalogue reads per Generate are already documented as not worth it.) No previous brief existed to compare.
