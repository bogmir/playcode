# Playcode daily brief, 2026-12-18 (cb4ba2d)
Focus: none.

## 20 of 76 questions open
Links: docs/stakeholder/preguntas.html#qN
**Easiest**
- q76 Le Cid date: 1637 or 1660? One fact.
- q7 The Rover's 40 hidden stage directions: show them? Yes/no.
- q28 Show the original cast's actors? Yes/no.
- q34 Are The Rover's and El hombre a la moda's epilogues part of the play? Yes/no.
- q70 Which genders may a character have? A short list.

**Most important**
- q66 Prologues on the wrong side: 45 texts in 33 plays wait on a yes (backlog C1 section).
- q68 Word before a number when a reader cites it. Numbering section waits on it, and q69 follows.
- q76 Le Cid: the date unblocks PC-69, the top "Next" item (several sources per play).
- q54 and q55 Relation kinds named in English, and transformation vs imitation. PC-69's relations table needs both.
- q14 Two Pyrame et Thisbé editions and three plays with no text: which to keep. Affects publishing.

## Round trip
- PC-18 Verse/prose/mixed rule (q23) is our proposal; 61 corpus files still say `verso`.
- PC-19 The original cast (q28) is stored and exported but shown nowhere.
- ida-y-vuelta "No" cells: the Where-the-text-came-from, Revision history and Original cast rows are not in HTML/PDF/EPUB, the play page or the static site.
- ida-y-vuelta "Not yet" rows: genre, places named in the text, where each scene is set.

## Top 3 features (verified in code)
1. **PC-40 Import page warnings never filled**: the results table has a dead warnings column. `lib/playcode_web/live/admin/import_live.ex:172` sets `validation_warnings = []`. Fix: fill from `TeiValidator`, or drop the column and the tuple's fifth element.
2. **PC-45 Import page writes each file twice**: the preview costs as much as the import (4.2 s vs 4.1 s on one fixture). `import_live.ex:93` calls `preview_import/1`, and `tei_import.ex:183` writes the whole file in a rolled-back transaction. Fix: show the numbering rule after the import, or compute it from the parsed file; or pass `numbering: false` as `tei_corpus.ex:82` does.
3. **PC-43 Word import writes no activity log**: nothing in `lib/playcode/import/word_parser.ex` (`import_content` at :917) writes an `activity_logs` row, so the replaced text leaves no trace. Fix: add an entry. The backlog says it asked the owner whether to use an `import` entry, and `tei_corpus` reads those for its last-import date, so check that first.
Stale in backlog: none found among those checked. I did not verify PC-2 (Folio words in search and endnotes) or PC-3 (cast-list tabs) in the code, since the read budget ran out. PC-42 (position collision, `word_draft.ex:34`) looks real but was not checked against the kept paratexts.

## Speed win
- `lib/playcode/statistics.ex:84-92`: `compute` walks `all_elements` seven times (`count_by_type` ×3, `count_split_verses`, `inline_stages`, `count_asides`, `count_aside_verses`).
- Change: one `Enum.reduce` that accumulates all the counters.
- Gain: unmeasured. It saves six list passes per play and is probably small, since results are cached per `content_version`. Time `Statistics.compute/1` on EMOTHE0010 with `:timer.tc`.
- Risk: low, because `@version` and the output map stay the same. It is a simplification only if the reduce reads clearly.
- The previous brief's pick, `search.ex:132-149`, is a different place.
