# Playcode brief 2026-12-05 (cc8ec30)

## 21 of 76 questions open
Easiest (one choice or fact):
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or not, one yes/no
- [q70](docs/stakeholder/preguntas.html#q70) Which genders a character may have: pick from a short list
- [q68](docs/stakeholder/preguntas.html#q68) The word before a cited number: one word
- [q73](docs/stakeholder/preguntas.html#q73) Whose name after "Edición digital para CANON 60": one name
- [q13](docs/stakeholder/preguntas.html#q13) Whom the 11 "Jodelle" witnesses name instead: one fact

Most important:
- [q66](docs/stakeholder/preguntas.html#q66) Confirm 45 prologues on the wrong side (33 plays); the whole PC-23 section waits on it
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date, 1637 or 1660; the PC-69 case play
- [q75](docs/stakeholder/preguntas.html#q75) Indent first verse of stanzas; blocks PC-70 (15,785 verses, 62 files)
- [q69](docs/stakeholder/preguntas.html#q69) Recount 16 hand-numbered plays; the numbering section waits on it
- [q54](docs/stakeholder/preguntas.html#q54) English names for the relation kinds; needed for PC-69 and the published site (see also q55, q56)

## Round trip (backlog)
- PC-70 `<l rend="indent">` is lost on import and would be erased on export (q75)
- PC-18 verse/prose "mixed" threshold; 61 corpus copies still labelled `verso` (q23)
- PC-19 original cast (`characters.actor`) printed nowhere (q28)
- PC-39 `stage@n` (376, mostly Hamlet and Timon) dropped on import

## Top 3 features, clear to implement (each checked in code)
1. **PC-41 Word import reads `document.xml` with regexes.** Text split by `<w:tab/>` or `<w:br/>` is lost; entities are decoded by hand. `lib/playcode/import/word_parser.ex:27,39-42` (`Regex.scan` on `<w:p>`/`<w:t>`, `unescape_xml`). Fix: read with Saxy as `TeiParser` does.
2. **PC-42 A Word import's rows can collide in position with kept paratexts.** Ties order by random id. `word_draft.ex:363` keeps hand paratexts untouched while `:371` numbers front matter from 0 and acts from 1. Fix: renumber the kept ones after the imported ones.
3. **PC-45 The import page writes each file twice.** The preview writes the file in a rolled-back transaction, then the import writes it again (4.2 s vs 4.1 s on a fixture). `import_live.ex:93` calls `preview_import(path)` without `numbering: false`. Fix: show the numbering rule after the import, or compute it from the parsed file.

Stale in backlog: none found among those checked. Skipped as waiting or a choice: PC-69 (questions open), PC-1 (UV), PC-2 (two options), PC-40 (fill or drop), PC-43 (owner), PC-70 (q75).

## One speed win
- `lib/playcode/export/static_site/records.ex:22` with `catalogue.ex:560`: every Generate rebuilds `search/records.js` from `preload_record/1` for all plays (characters, witnesses, performances with cast and actors).
- Change: skip the rewrite when no play's `content_version` moved since `build.json`, or preload only the changed plays and reuse the other entries. I did not check how `write_catalogue/3` is called, so it may already skip.
- Faster: a one-play Generate on the shared CPU stops running 5 association queries over about 400 plays. Gain unmeasured; time `Records.entries/2` with `:timer.tc` on a dev copy.
- Risk: medium; a changed company or actor name must still reach the entries, as `static_site_changes_test.exs` asserts. Different from yesterday's `Edition.load` item.
