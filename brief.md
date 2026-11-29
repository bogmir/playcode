# Playcode daily brief 2026-11-29 (commit 0599f9e)

Focus: none.

## 19 of 74 questions open ([preguntas](docs/stakeholder/preguntas.html))
**Easiest**
- [q7](docs/stakeholder/preguntas.html#q7) Rover's 40 stage directions: show or hide, one yes/no
- [q54](docs/stakeholder/preguntas.html#q54) English names of relation kinds: a list to correct
- [q70](docs/stakeholder/preguntas.html#q70) Genders a character may have: pick from RoleCall's three or more
- [q72](docs/stakeholder/preguntas.html#q72) Link translations to the original's RoleCall chart: yes/no
- [q73](docs/stakeholder/preguntas.html#q73) Whose name follows "Edición digital para CANON 60": one fact

**Most important**
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays; the whole C1 backlog section waits on it
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: the Numbering section waits on it
- [q69](docs/stakeholder/preguntas.html#q69) Renumber 16 hand-numbered plays: same section
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast: blocks the Round trip item and the "No" cells for cast
- [q14](docs/stakeholder/preguntas.html#q14) Plays with no text / duplicate Pyrame et Thisbé: corpus-wide, decides what the site publishes

## Round trip
- Verse/prose threshold (q23 follow-up): proposal applied, 61 dev plays "mixed"; corpus copies still say `verso`.
- Original cast (q28): stored and exported, printed nowhere; the table's cast cells say No.
- Cells short of yes: Revision history, Canon 60 source, cast, bibliography/places/performances (No in HTML/PDF/EPUB), HTML typed in text (Partly, 7 plays); Genre, text places, scene settings not imported.

## Top 3 features (clear to implement, verified in code)
1. **Word import writes no activity log** - `WordParser.import_content/2` (`lib/playcode/import/word_parser.ex:758`) has no `ActivityLog` call, unlike the other importers (`bibliography.ex:169`). Fix: log one row per import.
2. **Word importer reads document.xml with regexes** - `word_parser.ex:56-59` (`Regex.scan` on `<w:p>`/`<w:t>`) loses text split by `<w:tab/>`/`<w:br/>`; `unescape_xml` (`:28`) lacks numeric entities. Fix: parse with Saxy.
3. **Import page writes each file twice** - `lib/playcode_web/live/admin/import_live.ex:93` calls `preview_import(path)` whose `numbering/1` (`tei_import.ex:183`) writes the file in a rolled-back transaction (4.2 s vs 4.1 s). Fix: `numbering: false` there / show the rule after import.

Stale in backlog: none found among the candidates checked.

## Speed win
- `lib/playcode_web/live/admin/import_live.ex:93`: pass `numbering: false` (`tei_import.ex:181`) to the preview when the page does not print the numbering rule.
- Faster: halves the work of an admin import (a 4 s preview per file, so ~4 s saved per file; a 37-file batch saves ~2.5 min on a shared CPU). Measure: time `start_or_confirm` on a batch in dev.
- Risk: low; the preview's other fields (existing, bibliography, split verses) do not depend on numbering. Differs from yesterday's catalogue item.
