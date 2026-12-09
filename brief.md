# Playcode daily brief 2026-12-09 (cc8ec30)

## Questions: 21 of 76 questions open
**5 easiest** ([preguntas](docs/stakeholder/preguntas.html))
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 stage directions: show or hide, one yes/no
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date, 1637 or 1660: one fact
- [q73](docs/stakeholder/preguntas.html#q73) Whose name after "Edición digital para CANON 60": one name, 44 plays differ
- [q54](docs/stakeholder/preguntas.html#q54) English names for the relation kinds: they correct our list
- [q70](docs/stakeholder/preguntas.html#q70) Which genders a character may have: pick from a short list

**5 most important**
- [q75](docs/stakeholder/preguntas.html#q75) Indent the first verse of stanzas: unblocks PC-70 (15,785 verses, 62 files; the export would erase them)
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: whole C1 section waits (45 texts, 33 plays)
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number, and [q69](docs/stakeholder/preguntas.html#q69) recounting 16 hand-numbered plays: the Numbering section
- [q55](docs/stakeholder/preguntas.html#q55) / [q56](docs/stakeholder/preguntas.html#q56) transform vs imitate, borrowings: shape PC-69 and relations (priority)
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast: decides PC-19 (data stored, printed nowhere)

## Round trip (backlog, 3 open)
- PC-70 indent of verse lines lost on import and export; waits on q75
- PC-18 verse/prose "mixed" rule (61 plays); corpus copies still say `verso`; q23 follow-up open
- PC-19 `characters.actor` stored and exported, printed nowhere; q28

## Top 3 features (clear to implement, verified in code)
1. **PC-45 Import page writes each file twice**: preview rolls back a full write, so a TEI upload costs double (4.2 s vs 4.1 s on a fixture). `import_live.ex:93` calls `preview_import(path)`; fix: `numbering: false` as the round-trip sweep does, show the rule after the import.
2. **PC-41 Word reader parses `document.xml` with regexes**: misses `<w:t>` split by `<w:tab/>`/`<w:br/>`; entities decoded by hand, five only. `word_parser.ex:39-42` and `:27`; fix: read with Saxy SimpleForm like `TeiParser`.
3. **PC-42/44** (not re-verified for line; `word_draft.ex:34,257,269` number front matter and acts from 1/2 while kept paratexts keep their own position): renumber the kept paratexts after the imported ones. Check before starting.

Stale in backlog: PC-40 is still true (`import_live.ex:172`) but offers two fixes, so left out as a choice. PC-2, PC-69 wait on a choice or questions. None found fixed.

## Speed win
- `lib/playcode/export/static_site/edition.ex:67` -> `statistics.ex:28-46`: `get_statistics/2` re-queries `content_version` (and the stats row) per play though `Edition.load` has just loaded `play.content_version` (`:49`).
- Change: pass `play.content_version` in; drop the `content_version/1` query. Deletes code.
- Gain: one round trip per play, about 400 per Generate; small (seconds). Measure by counting queries (telemetry) in one `Edition.load`.
- Risk: low; keep the "version read before content" order. Nothing compiled or run. Different place from the last brief (`static_site.ex` `relatives/3`).
