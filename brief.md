# Playcode daily brief, 2026-12-26 (c0abf41)

Focus: none.

## 25 of 87 questions open ([preguntas](docs/stakeholder/preguntas.html))
**5 easiest**
- [q54](docs/stakeholder/preguntas.html#q54) English names of relation kinds: correct a proposed list.
- [q70](docs/stakeholder/preguntas.html#q70) Genders a character may have: pick from W/M/X-style options.
- [q87](docs/stakeholder/preguntas.html#q87) Who writes the sigla of ~100 sources: Playcode proposes, they accept.
- [q76](docs/stakeholder/preguntas.html#q76) Date of Le Cid: 1637 or 1660, one fact.
- [q7](docs/stakeholder/preguntas.html#q7) Show The Rover's 40 hidden short stage directions: yes/no.

**5 most important**
- [q66](docs/stakeholder/preguntas.html#q66) Confirm 45 prologues on the wrong side: gates PC-23 (C1), 33 plays.
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: unblocks the Numbering section, corpus-wide.
- [q69](docs/stakeholder/preguntas.html#q69) Recount sixteen hand-numbered plays: finishes Numbering.
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: the lead researcher's PC-69 (several sources per play) example.
- [q82](docs/stakeholder/preguntas.html#q82)/[q83](docs/stakeholder/preguntas.html#q83) Where the analytic sheet goes in TEI and on the site: publishing impact for every play.

## Round trip (backlog)
- PC-18: verse/prose label of 61 "mixed" plays is still `verso` in our corpus copies; waits on q23.
- PC-19: `characters.actor` is exported but shown nowhere; waits on q28.
- ida-y-vuelta.html: my parse found no cells short of "yes" beyond those two (not checked cell by cell).

## Top 3 features (clear to implement, verified in code)
1. **PC-41 Word importer reads document.xml with regexes**: misses text split by `<w:tab/>`/`<w:br/>`, decodes 5 entities, no numeric ones. `lib/playcode/import/word_parser.ex:27,39-42`. Fix: read with Saxy SimpleForm, as TeiParser does.
2. **PC-65 VIAF on `<author>`**: no author link in the file; `grep viaf lib` is empty. `lib/playcode/export/tei_xml.ex:193`. Fix: store the id, write `<author ref="http://viaf.org/viaf/N">`, read it back (add to complete_copy_test and ida-y-vuelta).
3. **PC-64 text's editor in `fileDesc`**: the `<editor>` of sourceDesc is not in titleStmt/editionStmt. `lib/playcode/export/tei_xml.ex:233,242,363`. Fix: also write it there.

Not listed because they wait on a choice: PC-2, PC-40 (fill or drop), PC-42, PC-43. No stale item found among those I read.

## Speed win
- `lib/playcode/export/static_site/search.ex:55` (`words/1`, called per line and note of every play indexed): an inline `~r/[\p{L}\p{N}]+/u` is rebuilt on each call under Elixir 1.19 / OTP 28; scan once with a precompiled pattern (`Regex.compile!` kept in `:persistent_term`, or `String.split` on non-letter/number classes).
- Gain: per call compile cost removed, roughly tens of µs times ~10^5 lines on the full corpus; measure with `:timer.tc` around `Search.index` of one big play on fly-sized CPU, then a full Generate.
- Risk: tokens must stay identical (`search_normalisation.json`, `EMOTHE.normalise` agreement); check the recompile claim first. Unverified, no compile run.
