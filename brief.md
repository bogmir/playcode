# Playcode brief 2026-12-10 (cc8ec30)

Current focus: none.

## 21 of 76 questions open ([preguntas.html](docs/stakeholder/preguntas.html))
**5 easiest**
- [q75](docs/stakeholder/preguntas.html#q75) Indent first verse of a stanza? yes/no; also unblocks PC-70 (15,785 lines)
- [q70](docs/stakeholder/preguntas.html#q70) Which genders a character may have: one short list
- [q71](docs/stakeholder/preguntas.html#q71) Where readers see gender: a choice
- [q73](docs/stakeholder/preguntas.html#q73) Whose name after "Edición digital para CANON 60": one name
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid: 1637 or 1660? one fact

**5 most important**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: the date PC-69 (priority, Next) is built around
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: PC-23 / C1 waits on it (two backlog refs)
- [q69](docs/stakeholder/preguntas.html#q69) Renumber 16 hand-numbered plays: PC-24, corpus-wide
- [q53](docs/stakeholder/preguntas.html#q53) Which "version" plays are later versions: feeds PC-26/PC-31 relations
- [q75](docs/stakeholder/preguntas.html#q75) Stanza indent: PC-70 would otherwise erase 15,785 indents on the next corpus export

## Round trip (backlog, ida-y-vuelta)
- PC-70 `<l rend="indent">`: 62 files, 15,785 lines; import and export both drop it (waits on q75)
- PC-19 original cast: stored and exported, printed nowhere (q28)
- PC-18 verse/prose form: our 9/10 threshold stands until the project answers q23

## Top 3 features (clear, verified in code)
1. **PC-68 Header texts printed raw** - an `<emph>` in a title, author or editor name shows `<<…>>` in HTML/PDF/EPUB front matter. `lib/playcode/export/download.ex:52,53,108,126,148` use `escape/1`; fix: print through `NoteMarkup.inline/3` (already `inline/3` at :413).
2. **PC-41 Word importer reads document.xml with regexes** - text split by `<w:tab/>`/`<w:br/>` is lost, numeric entities not decoded. `lib/playcode/import/word_parser.ex:27,39,41`; fix: read it with Saxy SimpleForm as `TeiParser` does.
3. **PC-54 Shared line's lead carries no note numbers** - a part after a noted part starts up to ~28px short. `lib/playcode/play_content/split_verses.ex:52` (`leads/1`), `download.ex:409` (`ghost/2`); fix: print the markers as plain `<sup>` (no id/link) in each renderer.

Stale in backlog: none found among those read. Skipped (waiting): PC-69 (q76), PC-70 (q75), PC-1 (UV), PC-2/40/42/45 (state options), PC-3 (checked only by name).

## Speed win
- `lib/playcode/import/tei_import.ex:308-325`: preview/summary runs ~18 `count_rows` aggregates per play (each schema counted twice: total and `origin == "tei"`).
- Change: one `GROUP BY origin` count per schema, derive both numbers. Fewer queries, less code.
- Gain: ~9 round trips per preview/dry-run; with 370 files in `--dry-run`, ~3,300 fewer queries (seconds, more on Fly's shared CPU). Measure with Ecto telemetry query count on one `preview_import`.
- Risk: low; counts must stay identical (test via existing preview tests). Different place from last brief (Edition/statistics). Nothing compiled or run.
