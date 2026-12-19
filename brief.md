# Playcode daily brief, 2026-12-19 (cb4ba2d)

Current focus: none.

## 20 of 76 questions open
Links: `docs/stakeholder/preguntas.html#qN`.
**5 easiest**
- q7 The Rover's 40 hidden stage directions: yes/no, show them or not
- q72 Link a translation to its original's RoleCall chart: yes/no
- q28 Show the original cast ("Mr. Betterton"): yes/no, one play
- q34 Epilogues of The Rover and El hombre a la moda: part of the play or not, two plays
- q70 Genders a character may have: offered answer (woman, man, X), confirm
**5 most important**
- q76 Le Cid, 1637 or 1660: the last open point of PC-69 (several sources), the lead researcher's priority
- q66 List of 45 prologues on the wrong side, 33 plays: gates PC-23 and the file corrections
- q68 / q69 Citation word and re-counting of hand-numbered plays: the numbering section waits on both
- q54-q56 Relation names in English, transformation vs imitation, borrowings: the vocabulary PC-69/PC-26 need
- q14 Two Pyrame et Thisbé editions, three plays with no text: decides which plays enter the corpus

## Round trip
- PC-18 Verse/prose threshold (q23) is our proposal; 61 corpus files still say `verso`, correct once answered
- PC-19 / q28: original cast is written to TEI, printed nowhere (ida-y-vuelta: No in HTML, play page, static site)
- ida-y-vuelta "No" cells: provenance of the digital text (152 plays), revision history (310), verse forms on the play page, statistics in the TEI

## Top 3 features (verified in code)
1. PC-41 Word importer reads `document.xml` with regexes: `lib/playcode/import/word_parser.ex:39-42`; text split by `<w:tab/>`/`<w:br/>` is lost, `unescape_xml` (:27) skips numeric entities. Fix: read through Saxy or `WordLayout`.
2. PC-40 Import page's warnings column is dead: `lib/playcode_web/live/admin/import_live.ex:172` always `[]`. Fix: fill from `TeiValidator`, or drop the column.
3. PC-45 Admin import writes each file twice: `import_live.ex:93` calls `preview_import/1`, whose `numbering/1` (`lib/playcode/import/tei_import.ex:183`) writes the file in a rolled-back transaction; 4.2 s against 4.1 s on one fixture. Fix: `numbering: false`, show the rule after the import.
Skipped: PC-69 (focus-like priority, but q76 open and a spec-sized project), PC-2, PC-42, PC-43, PC-37 (a choice or owner/corpus work).
**Stale in backlog:** none found among the candidates checked.

## Speed win
- `lib/playcode/export/static_site.ex:435` (`refresh_assets`): runs `Regex.replace(@stamped, ...)` over every published HTML file (~700 MB for 586 plays) after any asset change.
- Change: replace the regex with `String.replace(html, "?v=#{old}", "?v=#{new}")`, old stamp from `built.assets`; this deletes `@stamped`.
- Gain: unmeasured. A literal search skips the regex engine on every page, so the pass is probably several times faster on the shared CPU. Time `refresh_assets/2` after touching `style.css`.
- Risk: a crash-resume with mixed stamps leaves pages on an older stamp unless the old one is also matched.
