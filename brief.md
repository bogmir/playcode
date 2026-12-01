# Playcode daily brief 2026-12-01 (main @ 2421701)

Current focus: none.

## 20 of 75 questions open ([preguntas.html](docs/stakeholder/preguntas.html))
**5 easiest** (one fact or a plain choice):
- [q73](docs/stakeholder/preguntas.html#q73) Whose name after "Edición digital para CANON 60": one name to give.
- [q54](docs/stakeholder/preguntas.html#q54) English names of the relation kinds: the team offered to translate; ours are listed.
- [q37](docs/stakeholder/preguntas.html#q37) Mark the Spanish Tragedy Additions "Q4"?: yes/no for one play.
- [q13](docs/stakeholder/preguntas.html#q13) Whom the 11 "Jodelle" witnesses should name instead: one fact.
- [q7](docs/stakeholder/preguntas.html#q7) Show The Rover's 40 hidden stage directions?: yes/no.

**5 most important** (what they unblock):
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays; backlog C1 and the file corrections wait on it.
- [q69](docs/stakeholder/preguntas.html#q69) Recount 16 hand-numbered plays: backlog "Numbering", then Generate.
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: touches every play's citations.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast?: decides the Round trip item (actors printed nowhere).
- [q14](docs/stakeholder/preguntas.html#q14) Pyrame et Thisbé editions and three plays with no text: corpus content and publishing.

## Round trip (ida-y-vuelta, backlog "Round trip")
- Verse/prose label (q23 follow-up): the 61 "mixed" plays are still labelled `verso` in the corpus copies; correct when the project answers.
- Original cast (q28): `characters.actor` is kept and exported but printed nowhere, as on emothe.uv.es.
- Hamlet variants stay off (EMOTHE0010 `show_variants`) until its editor finishes the file; q2 is answered.
- Corpus copies keep stray numbers of 33 settled plays; a forced re-import makes them Manual again.

## Top 3 features (clear to implement, verified in code)
1. **Word importer reads document.xml with regexes**: `<w:t[^>]*>` also matches `<w:tab/>`, so text after a tab or break can be swallowed or misread, and only 5 entities are decoded. `lib/playcode/import/word_parser.ex:39-42` (unescape at :27). Fix: parse with Saxy, as TeiParser does.
2. **Word import position collisions**: the import numbers acts from a fixed 1 or 2, so a hand-typed paratext sharing a position is ordered by random id. `lib/playcode/import/word_draft.ex:34-36` (cast list at :257). Fix: renumber kept paratexts after the imported ones.
3. **Import page's warnings column is dead**: always `[]`, the column and its gettext strings never show anything. `lib/playcode_web/live/admin/import_live.ex:172`. Fix: fill from `TeiValidator`, or drop the column (small choice, the backlog allows either).

Stale in backlog: none found among those checked. Skipped as waiting on a choice or an answer: Folio words in search (open the switch or drop them), Word import activity log (asked of the owner), the import page's double write (two options).

## Speed win
- `lib/playcode/export/static_site.ex:490-495` (families/reached over `plays`) and `:515`: not profiled. Candidate for next time; the previous brief's search.ex idea (:131-146) is still unmeasured, so no new claim here.
- Honest note: this brief's search budget went to the features; no new speed win was verified. Next: grep `Repo.` calls inside `Enum` loops in `lib/playcode/export/static_site/pages/`.
