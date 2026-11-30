# Daily brief 2026-11-30 (8c39db0)

## 20 of 75 questions open
Easiest (a clear choice or one fact):
- [q75](docs/stakeholder/preguntas.html#q75) Indent first verse of a stanza? one yes/no, 15,785 verses in 62 files
- [q72](docs/stakeholder/preguntas.html#q72) Link translations to the original's RoleCall chart? yes/no
- [q7](docs/stakeholder/preguntas.html#q7) Show The Rover's 40 hidden stage directions? yes/no
- [q70](docs/stakeholder/preguntas.html#q70) Which genders a character may have? a short list to pick
- [q73](docs/stakeholder/preguntas.html#q73) Whose name follows "Edición digital para CANON 60"? one fact
Most important (unblock most):
- [q66](docs/stakeholder/preguntas.html#q66) Confirm prologues on the wrong side: 45 texts in 33 plays; C1 waits on it
- [q69](docs/stakeholder/preguntas.html#q69) Recount 16 hand-numbered plays: fixes numbers across the corpus
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: the numbering follow-up
- [q54](docs/stakeholder/preguntas.html#q54) English names for relation kinds: blocks the Relations section (with q55, q56)
- [q28](docs/stakeholder/preguntas.html#q28) Show original-cast actors? "Who sees the original cast" waits on it

## Round trip (docs/backlog.md, ida-y-vuelta.html)
- Verse/prose boundary (q23): our proposal is applied; 61 corpus copies still say `verso`, correct them on the answer
- Original cast (`characters.actor`, q28): stored and exported, printed nowhere
- Headings repeated in 10 files (0058, 0147, 0159, cast lists of 0033 0182 0198 0253 0267 0714 0779): fix the files, send with `reimport files`
- Gender, RoleCall link, Q2-only statistics: not stored or not shown yet (q70-72)

## Top 3 features, clear to implement (checked in the code)
1. **Word importer reads `document.xml` with regexes** - text split by `<w:tab/>`/`<w:br/>` is lost and only 5 entities decode, so Word imports can drop words. `lib/playcode/import/word_parser.ex:39-42` (and `unescape_xml`, :27). Fix: parse with Saxy, or read through `WordLayout`.
2. **Import page's validation warnings are never filled** - the warnings column and its gettext strings are dead. `lib/playcode_web/live/admin/import_live.ex:172` (`validation_warnings = []`). Fix: fill from `TeiValidator`, or drop the column and the tuple's fifth element.
3. **Word import position collisions** - front matter and acts are numbered from 1 while kept hand-typed paratexts keep theirs, so two items share a position and sort by random id. `lib/playcode/import/word_parser.ex` (numbering of its rows). Fix: renumber the kept paratexts after the imported ones (not re-checked beyond the item's text; read the numbering before starting).
Stale in backlog: none found among those checked. Skipped because they wait on a choice or an answer: Folio search/notes (two options), the cast-list note's tabs (no fix stated), the Word import's activity log (asked of the owner).

## Speed win
- `lib/playcode/export/static_site/search.ex:131-146`: build the postings in one `Enum.reduce` into a map keyed `{shard_key, word}` instead of `flat_map` of a tuple per word, then two `group_by` passes and a third `map_join`.
- Faster: it allocates one tuple per (line, word) pair, then regroups twice; one pass saves roughly a third of the index time per play, which Generate repeats for each changed play on the 1 GB machine. Measure: `:timer.tc` around the function over Hamlet's `edition`.
- Risk: low, but shard output order must stay stable (sort the words) or the site's fingerprint and diffs change. Not yet profiled: confirm the index is a real share of Generate first.
