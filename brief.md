# Playcode daily brief, 2026-12-20 (cb4ba2d)
Focus: none.

## 20 of 76 questions open
Links: `docs/stakeholder/preguntas.html#qN`
**5 easiest**
- q76 Le Cid's date, 1637 or 1660: one fact; unblocks PC-69 (spec's open item)
- q68 Word before a cited number: short multiple choice
- q70 Genders a character may have: a list to pick
- q54 Names of the relation kinds in English: a translation, no research
- q73 Whose name follows "Edición digital para CANON 60": one name
**5 most important**
- q76 Le Cid's date: the only open item of PC-69, the priority feature
- q66 Prologues on the wrong side: PC-23 (C1) waits on it, corpus-wide
- q55/q56 Adaptation kind, named source or not: shape PC-69's relation table, ahead of PC-26
- q69 Recount sixteen hand-numbered plays: numbering section waits on the project
- q28 Original cast visible to readers: PC-19, its row in ida-y-vuelta is "No" in HTML/PDF/EPUB, play page and site

## Round trip
- PC-18: where verse and prose ends (q23 follow-up); 61 plays' files still say `verso`, not read back.
- PC-19: original cast (12 actors, 1 play) is stored and exported but printed nowhere (q28).
- ida-y-vuelta "No" cells: revision history (307 files) and provenance (152 plays) reach no HTML/PDF/EPUB, page or site.
- Verse forms and statistics are absent from HTML/PDF/EPUB (verse forms only "in statistics" on the site).

## Top 3 features (clear to implement, checked in code)
1. PC-41 Word importer reads `document.xml` with regexes: `<w:t>` text split by `<w:tab/>`/`<w:br/>` is lost, entities decoded by hand. `lib/playcode/import/word_parser.ex:27,39-42`. Fix: read it with Saxy, as `TeiParser` does.
2. PC-40 Import page's warnings column is dead: always `[]`. `lib/playcode_web/live/admin/import_live.ex:172`. Fix: fill from `TeiValidator`, or drop the column and the tuple's fifth element.
3. PC-42 Word import numbers its front matter and acts from 1 (2 with a cast list) while kept hand-typed paratexts keep theirs, so ties order by random id. `lib/playcode/import/word_draft.ex:34-36,264-270`. Fix: renumber the kept paratexts after the imported ones.
Skipped (wait on an option or an answer): PC-2, PC-43, PC-45, PC-3 not re-verified. PC-37 edits corpus files by hand.
Stale in backlog: none found among the items read.

## Speed win
`lib/playcode/play_content.ex:1098-1120` (`load_play_content`): it loads only top-level elements, then preloads `children` three levels deep, each level with its own `:notes`, `element_characters` and `character` queries (about 13 queries per play, run once per play in every Generate and Edition load).
Change: drop `is_nil(e.parent_id)`, since nested elements carry `division_id` (`play_elements` schema doc, line 6); preload `notes` and `element_characters` once on the flat list, then build `children` in memory with `Enum.group_by(& &1.parent_id)`.
Gain: about 13 queries down to about 4 per play, and no repeated batch loads. On a 1 GB shared-CPU machine, where Generate is database-wait-bound, expect a few percent of the two hours. Measure with `Repo` query count/telemetry or `:timer.tc` around `load_play_content` on Hamlet. Not in the backlog or history.
Risk: children must keep their `position` order and `parent_id` nesting; `test/playcode/` round-trip and static-site tests cover it.
