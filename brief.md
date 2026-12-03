# Playcode brief 2026-12-03 (main @ cc8ec30)

Focus: none.

## Questions: 21 of 76 questions open
Easiest (yes/no or one fact), links `docs/stakeholder/preguntas.html#qN`:
- [q7](docs/stakeholder/preguntas.html#q7) Rover stage directions: show the 40 the old site hid? yes/no.
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: 1637 or 1660? One fact.
- [q72](docs/stakeholder/preguntas.html#q72) Translation links to the original's RoleCall chart? yes/no.
- [q75](docs/stakeholder/preguntas.html#q75) Indent each stanza's first verse? yes/no.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast's actors? yes/no.

Most important:
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: the catalogue's date search needs it, and PC-69 (priority) starts from Le Cid.
- [q53-q56](docs/stakeholder/preguntas.html#q53) Relation kinds (q55, q56 also adaptation vs appropriation): PC-69's table of relations and its filter wait on them.
- [q66](docs/stakeholder/preguntas.html#q66) List of prologues on the wrong side: 45 texts in 33 plays, blocks PC-23.
- [q68](docs/stakeholder/preguntas.html#q68), [q69](docs/stakeholder/preguntas.html#q69) Citing word and renumbering 16 hand-numbered plays: the whole Numbering section waits.
- [q75](docs/stakeholder/preguntas.html#q75) Indent: PC-70 (15,785 verses in 62 files, lost on import and export).

## Round trip (docs/backlog.md, ida-y-vuelta.html)
- PC-70: `<l rend="indent">` is ignored by `TeiParser` and `TeiXml`, so an export erases 15,785 indents (waits on q75).
- PC-19: the original cast (`characters.actor`) is stored and exported but printed nowhere (q28).
- PC-18: 61 plays labelled `verso` in our copies are "mixed" in Playcode; unmarked in the file, not read back (q23).
- PC-36: Hamlet v. 2632 exports as three stage directions, the source has one.

## Top 3 features (clear to implement, checked in code)
1. **PC-45 The import page writes each file twice.** `import_live.ex:93` calls `TeiImport.preview_import/1`, and `tei_import.ex:183-187` writes the whole file in a rolled-back transaction for the numbering (4.2 s against 4.1 s). Fix: show the numbering rule after the import, or compute it from the parsed file.
2. **PC-41 Word importer reads `document.xml` with regexes.** `word_parser.ex:39-42` scans `<w:p>` and `<w:t>` with `Regex.scan`, so text split by `<w:tab/>` or `<w:br/>` is missed, and `unescape_xml/1` (line 27) skips numeric entities. Fix: parse with Saxy, or read through `WordLayout`.
3. **PC-42 A Word import's rows collide in position with the paratexts it keeps.** `word_draft.ex:34` numbers acts from 1 or 2 while a hand-typed paratext keeps its own `position`, so two items at one position come out in random id order. Fix: renumber the kept paratexts after the imported ones.

Skipped: PC-2 and PC-40 are a choice between options, PC-43 was put to the owner, PC-37 needs corpus file edits.
Stale in backlog: none found among the items read.

## One speed win
- `lib/playcode/import/tei_import.ex:347-357` `edited_count/1` runs 11 separate `Repo.aggregate(:count)` queries on every preview, import-page visit and `--dry-run`.
- Change: one `UNION ALL` of the 11 counts (or `select count(*)` per table in a single `Repo.query`), summed once.
- Faster: 11 round trips become 1 on every preview (the corpus dry run does 370 of them); expect tens of ms per play on Fly's database link. Measure with `:timer.tc(fn -> TeiImport.preview_import(path, numbering: false) end)`.
- Risk: low; keep `origin: "tei"` only on the six file-origin tables.
- Skipped: yesterday's `Edition.scene_page/2`; PC-45 is a feature above.
