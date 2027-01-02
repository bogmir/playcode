# Playcode daily brief, 2027-01-02 (c0abf41)

## 25 of 87 questions open (focus: none)
**Easiest** (`docs/stakeholder/preguntas.html#qN`):
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 stage directions: yes/no, show or hide
- [q28](docs/stakeholder/preguntas.html#q28) Show original-cast actors?: yes/no (PC-19)
- [q34](docs/stakeholder/preguntas.html#q34) Are two epilogues part of the play?: two plays, yes/no
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid: 1637 or 1660?: one date, blocks PC-69's last open point
- [q87](docs/stakeholder/preguntas.html#q87) Who writes the ~100 source sigla?: one fact

**Most important:**
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: unblocks PC-23, 45 texts in 33 plays, then a corpus re-import
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: the only open point of PC-69, the lead researcher's priority
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: Numbering section waits on it, corpus-wide
- [q53](docs/stakeholder/preguntas.html#q53) Version/original of four plays: feeds the relations work (PC-26/69); q54-56 follow
- [q37](docs/stakeholder/preguntas.html#q37) Q4 Additions marking: PC-34 Hamlet/Spanish Tragedy `<code>` HTML (236 lines show raw `<sup>`)

## Round trip
- PC-18: verse/prose "mixed" rule stays an open question; 61 corpus copies still labelled `verso`
- PC-19: the original cast (`characters.actor`) is stored and exported but printed nowhere (q28)
- Other cells short of "yes" in ida-y-vuelta.html: not read this run (no stated gap beyond the two above)

## Top 3 features (clear to implement)
1. **PC-41 Word import reads `document.xml` with regexes**: misses text split by `<w:tab/>`/`<w:br/>`, no numeric entities, reads `<w:tabs>` into text. `lib/playcode/import/word_parser.ex:36-43` (still live, called at :16). Fix: parse with Saxy or read through `WordLayout`.
2. **PC-45 Admin import page writes each file twice**: preview writes the file in a rolled-back transaction, then imports (4.2 s vs 4.1 s on a fixture). `lib/playcode_web/live/admin/import_live.ex:93` + `tei_import.ex:183-187`. Fix: show the numbering after the import, or compute it from the parsed file.
3. **PC-3 cast list note loses tabs/empty `<p>`s**: NOT verified in code this run (the cast-list note reader was not found within the file budget, `tei_parser.ex:902` is the bibliographic note, not it). Confirm before building.
Skipped as not clear: PC-40 (fill or drop: a choice), PC-42 ("or the reverse"), PC-43 (asks the owner), PC-2 (two options).
Stale in backlog: none found.

## Speed win
- `lib/playcode/import/tei_import.ex:308-326,345-357`: `count_rows` and `edited_count` run ~30 separate `COUNT` queries per existing play (preview and import both).
- Change: one `UNION ALL` count query over the tables, or `select: {count(), filter}` per table merged; deletes the repeated helpers.
- Gain: small per play (~30 round trips to ~1); larger across a 370-file `--force` re-import where the DB is remote on Fly. Measure: `:timer.tc(fn -> TeiImport.preview_import(path, numbering: false) end)`.
- Risk: low; counts are asserted by the import preview tests. Differs from last brief (records.ex).
