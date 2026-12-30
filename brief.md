# Playcode daily brief, 2026-12-30 (commit c0abf41)

Current focus: none.

## Questions: 25 of 87 questions open
**5 easiest** (one fact or a yes/no)
- [q76](docs/stakeholder/preguntas.html#q76) Date of *Le Cid*: 1637 or 1660? One fact; PC-69's spec still waits on it.
- [q73](docs/stakeholder/preguntas.html#q73) Whose name follows "Edición digital para CANON 60"? One name.
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: a pick from a list.
- [q54](docs/stakeholder/preguntas.html#q54) English names of the relation kinds: a short word list.
- [q7](docs/stakeholder/preguntas.html#q7) Show The Rover's 40 hidden stage directions? Yes/no.

**5 most important**
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: gates PC-23 (C1), corpus-wide.
- [q69](docs/stakeholder/preguntas.html#q69) Recount 16 hand-numbered plays: gates PC-24/PC-25.
- [q76](docs/stakeholder/preguntas.html#q76) *Le Cid* date: the last open point of PC-69, the priority item.
- [q55](docs/stakeholder/preguntas.html#q55) / [q56](docs/stakeholder/preguntas.html#q56) Relation detail (transforms or imitates, names its source): shapes PC-69's relations table.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast: PC-19; the actors are stored and printed nowhere.

## Round trip
- PC-18 verse/prose "mixed" share (q23 follow-up): 61 plays are `verso` in our corpus copies until the project answers.
- PC-19 original cast (`characters.actor`) is edited and exported but not shown to readers (q28).
- PC-34/36/39: `<code>` HTML shown as text (7 plays), Hamlet v. 2632 cut in three stages, `stage@n` (376) dropped.
- PC-38: 2,508 `sp@who` references in 29 plays name no cast role, so those speeches lose their character in the statistics.

## Top 3 features, clear to implement (verified in code)
1. **PC-69 Several sources per play** (Next, priority). *Le Cid* is both a version and an adaptation, but a play holds one parent. `lib/playcode/catalogue/play.ex:81-82` (`parent_play_id`, `relationship_type`; 50 uses in lib/). Fix: a relations table, form list of sources, *obra fuente* filter, every relation in the TEI.
2. **PC-45 The import page writes each file twice.** The preview writes the whole file in a rolled-back transaction, then the import writes it again (4.2 s vs 4.1 s on one fixture). `lib/playcode_web/live/admin/import_live.ex:93` calls `preview_import(path)` for every file. Fix: pass `numbering: false`, or show the rule after the import.
3. **PC-41 The Word importer reads `document.xml` with regexes.** It misses `<w:t>` text split by `<w:tab/>` or `<w:br/>` and has no numeric entities. `lib/playcode/import/word_parser.ex:39-42` (`Regex.scan`), `:27` (`unescape_xml`). Fix: read it with Saxy, as `TeiParser` does.

Skipped (wait on someone or offer options): PC-1 (UV), PC-2 and PC-40 (choose between options), PC-3 (decided to keep).
**Stale in backlog:** none found among the candidates checked.

## Speed win
- `lib/playcode/export/static_site/search.ex:143` and `:78`: `shard_key/1` runs once per distinct word of every play and builds the whole `String.codepoints` list for a word of which it keeps two.
- Change: `def shard_key(<<a::utf8, b::utf8, _::binary>>), do: <<a::utf8, b::utf8>>`, plus clauses for a word of one or no character. Same result as the first two code points.
- Gain: a play has about 10–20k distinct words and the corpus is about 400 plays, so millions of calls skip a list allocation each; expect a few seconds off a shared-CPU Generate. Measure with `:timer.tc` around `write_play/2` on one play.
- Risk: low; it keeps the code-point semantics `search.js` relies on. A different place from the last brief (`Edition.load` statistics).
