# Playcode daily brief, 2026-12-29 (c0abf41)

Current focus: none.

## Questions: 25 of 87 open
**5 easiest** ([preguntas](docs/stakeholder/preguntas.html))
- [#76](docs/stakeholder/preguntas.html#q76) Le Cid date, 1637 or 1660: one fact, and PC-69 names it as still open
- [#54](docs/stakeholder/preguntas.html#q54) English names of the relation kinds: the team offered to translate its own list
- [#13](docs/stakeholder/preguntas.html#q13) Who replaces Jodelle on 11 witnesses: one name
- [#72](docs/stakeholder/preguntas.html#q72) RoleCall link on translations: yes or no
- [#7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or hide

**5 most important**
- [#66](docs/stakeholder/preguntas.html#q66) List of 45 prologues on the wrong side: it blocks PC-23 (C1), 33 plays
- [#68](docs/stakeholder/preguntas.html#q68) Word before a cited number: it blocks the numbering section, and #69 (16 hand-numbered plays) after it
- [#76](docs/stakeholder/preguntas.html#q76) Le Cid date: it finishes PC-69, the priority item
- [#56](docs/stakeholder/preguntas.html#q56) / [#55](docs/stakeholder/preguntas.html#q55) Kinds of relation (adaptation, appropriation): they shape the relations table of PC-69 and its record index
- [#34](docs/stakeholder/preguntas.html#q34) Epilogues of The Rover and El hombre a la moda: tied to #60 and #66, so it affects the prologue/epilogue rule corpus-wide

## Round trip (PC-18, PC-19 and the ida-y-vuelta cells short of "yes")
- PC-18 verse/prose "mixed" threshold: applied as proposed since 2026-11-09, question 23 still open
- PC-19 original cast (`characters.actor`) is stored and exported but printed nowhere: question 28
- PC-34 `<code>` literal HTML: 1,211 cases in 7 plays; PC-38 `sp@who` naming no cast role: 2,508 references in 29 plays
- PC-39 `stage@n` (376, mostly Hamlet and Timon) dropped on import

## Top 3 features, clear to implement (each checked in the code)
Skipped because they wait on a choice or an answer: PC-2 (two options), PC-40 and PC-45 (options), PC-42 ("or the reverse"), PC-43 (asked of the owner), PC-46 (question 50), PC-3 (the backlog says it is not an item).
1. **PC-41 Word importer reads `document.xml` with regexes.** Today `<w:t>` text split by `<w:tab/>`/`<w:br/>` is lost and `unescape_xml` knows 5 entities, no numeric ones. `lib/playcode/import/word_parser.ex:39,41` and `:27`. Fix: parse with Saxy as `WordLayout` and `TeiParser` do.
2. **PC-65 VIAF identifier on `<author>`.** Nothing in `lib/` or the migrations mentions VIAF (grep empty), so the author's link is lost in both directions. Export `lib/playcode/export/tei_xml.ex:193`, import `lib/playcode/import/tei_parser.ex:407-436`. Fix: `<author ref="http://viaf.org/viaf/…">`, a column on the play, a form field, a row in ida-y-vuelta, the complete_copy test.
3. **PC-34 `<code>` holding literal HTML**, 236 lines in 8 plays read "`<sup> Q4 </sup> [Draws his sword.]`". Its backlog entry says "Decided 2026-10-16", and its fix is cut off in the part I read, so check the text before starting (not verified in code).

**Stale in backlog:** none found with evidence. PC-44 ("Act 1" heading replaced) reads as a design choice and not a fix: `word_parser.ex:574` writes `"Act #{n}"` on purpose.

## Speed win (a different place from the last brief; none was on the branch)
- `lib/playcode/catalogue.ex:541` + `lib/playcode/statistics.ex:29-46` + `lib/playcode/export/static_site/edition.ex:50,67`: `Edition.load` loads the play with `:statistic` preloaded, then `Statistics.get_statistics/2` reads the same `play_statistics` row again and queries `content_version` again, which the loaded play already holds.
- Change: pass the play to `get_statistics`, which reads the version from it and the row from the preload, or drop `:statistic` from the `with_all` that the export uses.
- Gain: 2 queries and one JSONB read per play, about 1-3 ms each on a shared CPU, so about 1 s over 400 plays. Small, since the export spends about 0.5 s per play written. Measure by counting queries per `Edition.load` in the Ecto telemetry.
- Risk: low. The version must still be read before the content, as the comment at `statistics.ex:48` says.
