# Playcode brief, 2026-12-08 (cc8ec30)

Current focus: none.

## 21 of 76 questions open ([preguntas](docs/stakeholder/preguntas.html))
**5 easiest**
- [q72](docs/stakeholder/preguntas.html#q72) RoleCall link: yes/no, a translation links to its original's chart
- [q7](docs/stakeholder/preguntas.html#q7) The Rover: show the 40 hidden short stage directions? Yes/no
- [q70](docs/stakeholder/preguntas.html#q70) Genders: woman, man, X is proposed; confirm or amend
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date: 1637 or 1660, one fact
- [q54](docs/stakeholder/preguntas.html#q54) English names of the relation kinds: correct a short table

**5 most important**
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays wait on a yes (PC-23)
- [q69](docs/stakeholder/preguntas.html#q69) Renumber 16 hand-numbered plays (PC-24; PC-25 follows)
- [q75](docs/stakeholder/preguntas.html#q75) Indent every stanza's first verse: decides how far PC-70 goes (62 files, 15,785 verses; 35 comedias mark no stanza)
- [q54](docs/stakeholder/preguntas.html#q54)-[q56](docs/stakeholder/preguntas.html#q56) Relation names and kinds: hold PC-26 (the relations phase after PC-69)
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast's actors: PC-19, 12 actors of The Way of the World stored, printed nowhere

## Round trip
- PC-70: `<l rend="indent">` is lost on import and export (15,785 verses in 62 files); the next corpus export would erase them
- PC-18: the 61 plays labelled `verso` in our corpus copies are really mixed; waits on q23's follow-up
- PC-19: `characters.actor` is stored and exported but printed nowhere (q28)
- ida-y-vuelta.html: 58 cells marked "imp" (short of yes), the rest of the table is yes

## Top 3 features (clear to implement, checked in code)
1. **PC-70 indent mark** - readers lose the stanza indent emothe.uv.es printed (803 lines in El prado de Valencia). `tei_parser.ex:1719` reads `rend` into a field but nothing stores or writes it for verse lines. Fix: per-line mark on `play_elements`, read from and written to `rend="indent"`, `{m}` in Word, a checkbox, every output; joins complete_copy_test and ida-y-vuelta. (The 35 unmarked comedias wait on q75 and stay out.)
2. **PC-28 status change not logged** - nobody can tell who marked El Adonis complete on 2026-11-17. `play_detail_live.ex:68` `set_status` calls `Catalogue.update_play_from_form/2` (`catalogue.ex:328`), which logs nothing, while delete at `:52` does. Fix: `LiveHelpers.log_activity` on success.
3. **PC-29 emphasised aside refused** - FileMaker's EMOTHE0398 (The Roman actor) fails to import whole. `element.ex:333` `validate_aside_markers` uses `InlineMarkup.holds?` (`inline_markup.ex:422`), a plain `String.contains?` that sees the `aside` inside `<<aside>>`. Fix: ignore a marker inside `<<…>>`.

**Stale in backlog:** none found.

## Speed win
- `lib/playcode/export/static_site.ex:517` (`relatives/3`) and `:527` (`published_plays/1`) call `Catalogue.list_plays()` for every row, then filter in Elixir; `:316`, `:166` and `:195` do the same.
- Change: for `relatives/3`, a query on `parent_play_id`/`id` in the two id sets; for `published_plays/1`, `where code in ^codes`.
- Gain: small. It saves loading every play's rows on each call, a second or so on the 1 GB machine. I did not check `list_plays`' preloads; time `Catalogue.list_plays()` in `mix run`. A bigger win may be there if it preloads heavily.
- Risk: low, but keep the sort and the archived filter identical. Nothing compiled or run.
