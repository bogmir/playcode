# Playcode brief, 2026-12-24 (c0abf41)

Current focus: none.

## 25 of 87 questions open
**5 easiest**
- [q72](docs/stakeholder/preguntas.html#q72) RoleCall link for translations: yes/no.
- [q70](docs/stakeholder/preguntas.html#q70) Character genders: woman/man/X or other words; a short pick.
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or not, one yes/no.
- [q86](docs/stakeholder/preguntas.html#q86) What the central bibliography holds: multiple choice, one option recommended.
- [q54](docs/stakeholder/preguntas.html#q54) English names for the kinds of relation: correct a table we drafted.

**5 most important**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date, 1637 or 1660: PC-69 (the priority item, spec still lists it open).
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays, the whole C1 section of the backlog.
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: the Numbering section waits on it.
- [q69](docs/stakeholder/preguntas.html#q69) Renumber 16 plays counted by hand: also Numbering.
- [q14](docs/stakeholder/preguntas.html#q14) Two Pyrame et Thisbé editions and three plays with no text: decides what gets published.

## Round trip
- PC-18 verse/prose "mixed" rule (q23 follow-up) is applied as our proposal; 61 corpus copies still say `verso` until the project answers.
- PC-19 the original cast (`characters.actor`) is stored and exported but printed nowhere; waits on q28.
- `ida-y-vuelta.html` has 57 "Imported data" cells; I did not classify which fall short of "yes".

## Top 3 features (verified in the code, nothing waiting on anyone)
Nothing in "Next" qualifies: PC-69 and PC-1 wait (q76, UV); PC-2 offers two options (the owner picks); PC-3 is a note with no stated fix. So from Medium Priority:
1. **PC-41 Read the Word `document.xml` with Saxy.** Regexes miss `<w:t>` text split by `<w:tab/>`/`<w:br/>`, decode only five entities and read `<w:tabs>` settings into text (2 lines of Le Juif de Malte). `lib/playcode/import/word_parser.ex:39,41` (`Regex.scan`), `:27` (`unescape_xml`). Fix: parse with Saxy, or read through `WordLayout`.
2. **PC-45 The import page writes each file twice.** The preview writes and rolls back the whole file (4.2 s against 4.1 s on one fixture), then the import repeats it. `lib/playcode_web/live/admin/import_live.ex:93`. Fix: `preview_import(path, numbering: false)` there, show the rule after the import.
3. **PC-40 Dead validation warnings column.** Always `[]`, so the results column and its gettext strings never show anything. `lib/playcode_web/live/admin/import_live.ex:172`. Fix: fill it from `TeiValidator` or drop the column. Note it names two options; dropping is the cheap one, so confirm with the owner.

Stale in backlog: none found. PC-42 and PC-44 not checked (file budget).

## Speed win
- `lib/playcode/export/static_site/edition.ex:50,67` with `lib/playcode/catalogue.ex:542` and `lib/playcode/statistics.ex:29-31`: `with_all/2` preloads `:statistic`, then `Statistics.get_statistics/2` reads `content_version` and the statistic again. Read the preloaded row, or pass it in, which saves two queries per play.
- Gain is small: about 2 queries x 400 plays, under a second a full Generate even on the slow CPU; measure by counting Ecto queries for one `Edition.load/1`. Not a hotspot: I found none in the 8 files read, and `static-site-improvements.md:197` already rules out the catalogue re-reads.
- Risk: low; the stale-check on `content_version` must stay a fresh read, so only the second statistic query goes. This is a different place from the last brief (`Statistics` sums).
