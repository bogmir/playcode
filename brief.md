# Playcode brief, 2026-12-23 (main @ c0abf41)
Current focus: none.

## 25 of 87 questions open ([preguntas.html](docs/stakeholder/preguntas.html))
**Easiest**
- [q87](docs/stakeholder/preguntas.html#q87) Sigla of each source: the team only approves or edits a list we propose.
- [q76](docs/stakeholder/preguntas.html#q76) Date of Le Cid: 1637 or 1660, one fact.
- [q70](docs/stakeholder/preguntas.html#q70) Genders a character may have: pick from three words.
- [q13](docs/stakeholder/preguntas.html#q13) Who replaces Jodelle on 11 witnesses: one name.
- [q85](docs/stakeholder/preguntas.html#q85) Cite performances like witnesses? Yes/no against a mock-up.
**Most important**
- [q76](docs/stakeholder/preguntas.html#q76) Last open piece of PC-69 (several sources per play), the top-priority item.
- [q66](docs/stakeholder/preguntas.html#q66) Confirms 45 prologues in 33 plays; the whole "Prologues on the wrong side" section waits on it.
- [q69](docs/stakeholder/preguntas.html#q69) / [q68](docs/stakeholder/preguntas.html#q68) Renumbering 16 hand-numbered plays, and the citation word; the Numbering section waits.
- [q54](docs/stakeholder/preguntas.html#q54)-[q56](docs/stakeholder/preguntas.html#q56) Names and kinds of relation: PC-26 cannot be finished without them.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast? Decides PC-19 and 3 "No" cells in ida-y-vuelta.

## Round trip
- PC-18: the verse/prose threshold (q23 follow-up) is our proposal; 61 plays still labelled `verso` in our corpus copies.
- PC-19: `characters.actor` is edited and exported but never printed (q28); 3 "No" cells (downloads, play page, site).
- ida-y-vuelta "No" cells also: the performances in downloads (note 18), "Procedencia" (note 20), the file's revision record (note 28).

## Top 3 features (clear to implement, verified in code)
1. **PC-41 Word importer reads `document.xml` with regexes**: text split by `<w:tab/>`/`<w:br/>` is lost, numeric entities are not decoded. `lib/playcode/import/word_parser.ex:39-43`, `:27`. Fix: read with Saxy as `TeiParser` does.
2. **PC-54 A shared line's lead carries no note numbers**: a part after one with a note starts up to ~28px short. `lib/playcode/play_content/split_verses.ex:52-72` (`lead` joins bare `content`). Fix: print the markers as a plain `<sup>`, no id or link, in each renderer.
3. **PC-45 The import page writes each file twice**: `preview_import/1` runs `numbering/1` in a rolled-back write, as costly as the import (4.2 s vs 4.1 s). `lib/playcode_web/live/admin/import_live.ex:93`, `tei_import.ex:142`. Fix: `numbering: false` there, show the rule after the import.
(Skipped as waiting on a choice: PC-2, PC-40, PC-42, PC-43.)

**Stale in backlog:** none found among the candidates checked.

## Speed win
- `lib/playcode/statistics.ex:94,125,132`: `Enum.map(...) |> Enum.sum()` builds a throwaway list per metric; use `Enum.sum_by/2` (Elixir 1.18+) or `Enum.reduce`.
- Gain is small: less garbage on each recompute of a play's statistics (only when `content_version` moved), so a few percent of that call at most; measure with `:timer.tc(Statistics.compute...)` on Hamlet on `+S 1`.
- Risk: none, same result; it deletes code. Honest caveat: no big hotspot found in 8 files, since `list_plays` and per-original loads were measured already (`static-site-improvements.md:197`, `history.md:56`).
