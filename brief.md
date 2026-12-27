# Playcode daily brief, 2026-12-27 (c0abf41)

Focus: none.

## Questions: 25 of 87 questions open
**5 easiest** (multiple choice / one fact)
- [q70](docs/stakeholder/preguntas.html#q70) Genders a character may have - three words offered (woman, man, X) or others.
- [q71](docs/stakeholder/preguntas.html#q71) Where readers see gender - tick the places.
- [q72](docs/stakeholder/preguntas.html#q72) RoleCall link on translations - yes/no.
- [q86](docs/stakeholder/preguntas.html#q86) What the central bibliography holds - recommended option given.
- [q87](docs/stakeholder/preguntas.html#q87) Who writes the source sigla - recommended option given.

**5 most important**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date (1637/1660) - last open point of PC-69, the priority item.
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side - 45 texts in 33 plays; blocks PC-23 and the file corrections.
- [q68](docs/stakeholder/preguntas.html#q68) Citation word before a number - the Numbering section waits on it.
- [q82](docs/stakeholder/preguntas.html#q82) Where the "ficha analítica" goes in TEI - decides front/back export of performances and bibliography.
- [q83](docs/stakeholder/preguntas.html#q83) Separate ficha page on the site - changes every play's published layout (with q85-q87).

## Round trip
- PC-18: verse/prose "mixed" threshold applied (61 plays); q23 follow-up still open, corpus copies still labelled `verso`.
- PC-19: `characters.actor` is written to TEI but printed nowhere; waits on q28.
- PC-34/36: Hamlet's Q4 Additions still unread (q37); v. 2632 stays three stages.
- PC-39: `stage@n` (376, Hamlet/Timon) is dropped on import (`tei_parser.ex:1863` reads no `n`).

## Top features (clear to implement)
1. **PC-41 Word importer reads `document.xml` with regexes** - `<w:t>` split by `<w:tab/>`/`<w:br/>` is missed, numeric entities not decoded, `<w:tabs>` leaks into text. `lib/playcode/import/word_parser.ex:39-42`, `:27-33`. Fix: parse with Saxy, or read through `WordLayout`.
2. **PC-45 Admin import page writes each file twice** - preview's `numbering/1` imports in a rolled-back transaction, then the import runs (4.2 s vs 4.1 s). `lib/playcode/import/tei_import.ex:142`, `lib/playcode_web/live/admin/import_live.ex:93`. Fix: show numbering after the import or compute it from the parsed file; `numbering: false` already exists.
3. Only two found. PC-37 (exits typed as speech) can't be checked: `doc/tei_corpus/` is absent here. The rest wait on a question, a choice (PC-40, PC-2, PC-42) or the owner (PC-43).

Stale in backlog: none found.

## Speed win
- `lib/playcode/statistics.ex:70-95` (`compute/1`): `all_elements` is walked about eight times (three `count_by_type`, split verses, asides, aside verses, inline stages, words).
- Change: one `Enum.frequencies_by(& &1.type)` plus one reduce for split/aside/inline counts. Fewer passes over the largest lists in a play; small gain, runs only when `content_version` moved. Measure with `:timer.tc(&Statistics.recompute/1)` on Hamlet.
- Risk: low; compare the output map before and after for the corpus. Differs from the previous brief's place (`search.ex`). Not compiled or run.
