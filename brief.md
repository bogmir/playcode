# Playcode daily brief, 2026-12-11 (cc8ec30)

Current focus: none.

## Questions: 21 of 76 questions open
**5 easiest** (one fact or a pick):
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date, 1637 or 1660: one fact; also finishes PC-69's open point
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or not, yes/no
- [q13](docs/stakeholder/preguntas.html#q13) Who replaces Jodelle on 11 witnesses: one name
- [q73](docs/stakeholder/preguntas.html#q73) Whose name after "Edición digital para CANON 60": a name
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast's actors: yes/no (PC-19)

**5 most important**:
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date: the one open point of PC-69, the priority item
- [q66](docs/stakeholder/preguntas.html#q66) List of 45 prologues on the wrong side in 33 plays: unblocks PC-23 (C1) and corpus fixes
- [q68](docs/stakeholder/preguntas.html#q68) / [q69](docs/stakeholder/preguntas.html#q69) Citation word and recount of 16 hand-numbered plays: the Numbering section
- [q75](docs/stakeholder/preguntas.html#q75) Indent the first verse of every stanza: 15,785 verses in 62 files, joins PC-70
- [q54](docs/stakeholder/preguntas.html#q54)-[q56](docs/stakeholder/preguntas.html#q56) Relation kinds in English, adaptation kinds: the schema of PC-69/PC-26

## Round trip (backlog, "Round trip")
- PC-70 indented verse: the import now keeps `rend` on verse lines (`tei_parser.ex:1719`, `tei_xml.ex:1447`), so the item's "ignored" is stale; open: Content-tab checkbox, `{m}` in Word, outputs
- PC-18 verse/prose "mixed" label: 61 corpus copies still say `verso`; waits on q23's answer
- PC-19 original cast actors: stored, edited, printed nowhere (q28)
- ida-y-vuelta: cells short of "yes" include "Partly" in Read from TEI (note 7) and "No" in Downloads (note 20)

## Top 3 features, clear to implement
1. **PC-40 Dead validation-warnings column** - the import results table has a warnings column that is always empty; `lib/playcode_web/live/admin/import_live.ex:172` sets `validation_warnings = []`. Fix: fill from `TeiValidator` or drop the column and the tuple's fifth element.
2. **PC-45 Import page writes each file twice** - the preview settles the numbering by importing in a rolled-back transaction, as costly as the import (4.2 s vs 4.1 s); `import_live.ex:93` calls `TeiImport.preview_import(path)` with numbering on (`tei_import.ex:142`). Fix: `numbering: false` there and show the rule after the import, or compute it from the parsed file.
3. **PC-41 Word importer reads `document.xml` with regexes** - `<w:t>` text split by `<w:tab/>`/`<w:br/>` is lost and `<w:tabs>` leak into text; `lib/playcode/import/word_parser.ex:39-42`, hand `unescape_xml/1` at `:27`. Fix: parse with Saxy or read through `WordLayout`.

Stale in backlog: PC-70's "TeiParser and TeiXml ignore the attribute" (see above; the rest of the item stands). PC-2, PC-37, PC-42, PC-43 not checked (budget).

## Speed win
- `lib/playcode/export/static_site/edition.ex:50,67` with `catalogue.ex:541`: `Edition.load` preloads `:statistic` (a JSONB blob) with the play, then `Statistics.get_statistics/2` (`statistics.ex:28-31`) reads `content_version` and the same row again.
- Change: compare `play.content_version` with `play.statistic` already in hand, and call `compute_and_store` only on a miss: deletes 2 queries and a second blob load per play.
- Gain: small, about 2 of the ~15 queries per play over 394 plays, perhaps seconds of the two-hour run; measure with Ecto telemetry query counts during `mix playcode.export.site`. A bigger win needs a profile first.
- Risk: the content_version-before-content ordering (`edition.ex:46-49`) must hold; take the version from the play row read first.
