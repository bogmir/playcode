# Daily brief 2026-12-06 (cc8ec30)

Focus: none. MCP tidewave failed to connect (unused here).

## 21 of 76 questions open ([preguntas](docs/stakeholder/preguntas.html))
**5 easiest**
- [q54](docs/stakeholder/preguntas.html#q54) English names of relation kinds: a list to correct.
- [q70](docs/stakeholder/preguntas.html#q70) Which genders a character may have: pick from three.
- [q72](docs/stakeholder/preguntas.html#q72) Translation links to original's RoleCall chart: yes/no.
- [q75](docs/stakeholder/preguntas.html#q75) Indent the first verse of each stanza: yes/no.
- [q76](docs/stakeholder/preguntas.html#q76) Date of Le Cid, 1637 or 1660: one fact.

**5 most important**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: the only open piece of PC-69 (priority, several sources per play).
- [q54](docs/stakeholder/preguntas.html#q54)/[q55](docs/stakeholder/preguntas.html#q55)/[q56](docs/stakeholder/preguntas.html#q56) Relation kinds and names: the vocabulary the relations table (PC-69/PC-26) needs.
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays, blocks PC-23.
- [q68](docs/stakeholder/preguntas.html#q68)/[q69](docs/stakeholder/preguntas.html#q69) Citation word and 16 hand-numbered plays: corpus-wide numbering.
- [q75](docs/stakeholder/preguntas.html#q75) Indent stanzas: 15,785 verses in 62 files, tied to PC-70.

## Round trip (short of "yes")
- PC-70 `<l rend="indent">`: import and export ignore it; 15,785 verses in 62 files lost.
- PC-19 original cast (`characters.actor`): stored and exported, printed nowhere; waits on q28.
- PC-18 verse/prose form: our proposal applied, files' labels unmarked; waits on q23.
- Corpus copies still label 61 mixed plays `verso`.

## Top 3 features (clear to implement, verified in code)
1. **PC-70 indented verse** - every indent is lost on import and a corpus refresh would erase them from the files. `lib/playcode/import/tei_parser.ex` and `lib/playcode/export/tei_xml.ex` have no `rend="indent"` handling (grep). Fix: per-line mark on `play_elements`, read/write `rend`, `{m}` in Word, checkbox in Content tab.
2. **PC-41 Word importer regexes** - `<w:t>` text split by `<w:tab/>`/`<w:br/>` is missed and numeric entities are not decoded. `lib/playcode/import/word_parser.ex:39-42`, `:27`. Fix: parse with Saxy or read through `WordLayout`.
3. **PC-40 dead validation warnings** - the import results column is always empty. `lib/playcode_web/live/admin/import_live.ex:172`. Fix: fill from `TeiValidator`, or drop the column and the tuple's fifth element.
(Skipped: PC-69, still waits on q76; PC-2 is a choice between options; PC-1 waits on UV.)

Stale in backlog: none found.

## One speed win
- `lib/playcode/statistics.ex:29-31` (via `edition.ex:67`): `get_statistics` runs two queries per play, `content_version` then `PlayStatistic`.
- Change: one query joining `play_statistics` to `plays` (or reading `content_version` with the play already loaded).
- Gain: one query fewer per play per Generate, about 400 round trips; small, measure with the query count in a dev Generate log.
- Risk: low. I looked for a larger win (Repo in an Enum loop in export/) and grep found none; PC-45 (preview writes the file twice) is listed already.
