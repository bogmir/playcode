# Playcode brief 2026-12-22 (c70f9c8)
Current focus: none.

## 23 of 84 questions open
**5 easiest** (links: docs/stakeholder/preguntas.html#qN)
- q72 RoleCall link for translations: yes/no
- q70 Genders offered: pick from three words
- q54 English names of relation kinds: a list to correct
- q13 Jodelle attribution on 11 witnesses: one name to give
- q7 The Rover's 40 stage directions: show or hide

**5 most important**
- q66 Prologues on the wrong side: 45 texts in 33 plays wait (backlog C1 section)
- q76 Le Cid's date: PC-69 (several sources, the priority item) leaves it open
- q68 Word before a cited number: the Numbering section waits on it
- q69 Re-count 16 hand-numbered plays: Numbering section
- q14 Pyrame et Thisbé editions and 3 plays with no text: corpus content

## Round trip
- PC-18 Verse/prose "mixed" threshold (q23 follow-up): the 61 corpus copies still say `verso`.
- PC-19 Original cast (`characters.actor`) printed nowhere: q28.
- ida-y-vuelta.html has no further gaps in the Round trip section.

## Top 3 features (clear to implement, each checked in code)
1. PC-40 Import page warnings never filled: `lib/playcode_web/live/admin/import_live.ex:172` sets `validation_warnings = []`, so the column is dead. Fix: fill from `TeiValidator`, or drop the column.
2. PC-41 Word importer reads XML with regexes: `lib/playcode/import/word_parser.ex:39-42`, `unescape_xml` at :27. Text split by `<w:tab/>`/`<w:br/>` is missed. Fix: parse with Saxy or `WordLayout`.
3. PC-45 Admin import writes each file twice: `import_live.ex:93` calls `preview_import/1`, whose `numbering/1` (`tei_import.ex:183`) writes the file in a rolled-back transaction, 4.2 s against 4.1 s. Fix: show numbering after the import, or compute it from the parsed file.

Stale in backlog: none found. PC-2 and PC-3 were skipped because PC-2 offers a choice between options. PC-42 and PC-44 were not checked within the file budget.

## Speed win
No new candidate within the budget. `relatives/3` and the repeated `list_plays/1` reads (`static_site.ex:166,195,517`) are already measured and closed in `docs/static-site-improvements.md:197`, and the original's single load is done (history 2026-11-13). PC-45 is the only import-side win in sight, and it is listed above as a feature.
