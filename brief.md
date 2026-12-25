# Playcode brief, 2026-12-25 (c0abf41)

Current focus: none. Main is unchanged since the last brief.

## 25 of 87 questions open
**5 easiest**
- [q72](docs/stakeholder/preguntas.html#q72) RoleCall link for translations: yes/no.
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or not, one yes/no.
- [q70](docs/stakeholder/preguntas.html#q70) Character genders: woman/man/X or other words, a short pick.
- [q54](docs/stakeholder/preguntas.html#q54) English names for the kinds of relation: correct a table we drafted.
- [q86](docs/stakeholder/preguntas.html#q86) What the central bibliography holds: multiple choice.

**5 most important**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date, 1637 or 1660: the one open point of PC-69, the priority item.
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays, the whole C1 section (PC-23).
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: the Numbering section waits on it.
- [q69](docs/stakeholder/preguntas.html#q69) Renumber 16 hand-counted plays (PC-24, PC-25).
- [q14](docs/stakeholder/preguntas.html#q14) Two Pyrame et Thisbé editions and three plays with no text: decides what is published.

## Round trip
- PC-18 verse/prose "mixed" rule is our proposal; 61 corpus copies still say `verso` until the project answers.
- PC-19 the original cast (`characters.actor`) is stored and exported but printed nowhere; waits on q28.
- PC-37 six lines end in an untagged `Exit.` inside `<l>`/`<p>`; each needs a `<stage>` in the corpus file.
- PC-38/39: 2,508 `sp@who` that name no cast role and 376 dropped `stage@n`; no decision yet.

## Top 3 features (verified in the code)
Nothing in "Next" qualifies: PC-69 waits on q76, PC-1 on UV, PC-2 offers two options, PC-3 has no stated fix. From Medium Priority:
1. **PC-41 Word `document.xml` read with regexes.** Text split by `<w:tab/>`/`<w:br/>` is missed; only five entities are decoded; `<w:tabs>` settings leak into text. `lib/playcode/import/word_parser.ex:39,41` (`Regex.scan`), `:27` (`unescape_xml`). Fix: parse with Saxy, as `TeiParser` does.
2. **PC-45 The admin import writes each file twice.** Preview writes and rolls back the whole file just to name the numbering rule (4.2 s against 4.1 s). `lib/playcode_web/live/admin/import_live.ex:93` calls `preview_import(path)`; the `numbering: false` option exists (`tei_import.ex:138,181`). Fix: skip it there, show the rule after the import.
3. **PC-40 Dead validation-warnings column.** Always `[]` (`import_live.ex:172`), so the column and its strings never show. Fix: drop it (the cheap way) or fill it from `TeiValidator`; the item names both, so the owner may want to pick.

Stale in backlog: none found. PC-42 is partly covered for TEI (`tei_import.ex:409-421` renumbers kept paratexts); the Word side (`word_draft.ex:46,365`) keeps their positions, so it still looks open. PC-44 and PC-13 not checked.

## Speed win
- `lib/playcode/catalogue.ex:560-569` (`preload_record`, called from `static_site/records.ex:22`): the catalogue loads every column of every character of all published plays, but `records.ex:110-111` reads only `name` and `is_hidden`.
- Change: preload characters with `select: struct(c, [:id, :play_id, :name, :is_hidden, :position])`, so the long descriptions never leave Postgres. It adds no code.
- Gain: a few thousand rows with descriptions and one big transfer fewer per Generate that rewrites the catalogue; measure with `:timer.tc(fn -> Catalogue.preload_record(plays) end)` on prod's shared CPU. The catalogue is rewritten alone, so it is not the 2-hour part.
- Risk: low; any other caller of `preload_record` that reads another character field would break (grep it first). Different place from the last brief (`Edition` statistics).
