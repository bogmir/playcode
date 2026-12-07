# Playcode brief, 2026-12-07 (cc8ec30)

Focus: none.

## 21 of 76 questions open ([preguntas](docs/stakeholder/preguntas.html))
**Easiest**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid, 1637 or 1660: one date, and it closes PC-69's last open point
- [q68](docs/stakeholder/preguntas.html#q68) Word before a cited number: one word to choose
- [q70](docs/stakeholder/preguntas.html#q70) Which genders a character may have: a short list to approve
- [q75](docs/stakeholder/preguntas.html#q75) Indent the first verse of every stanza: yes or no
- [q73](docs/stakeholder/preguntas.html#q73) Whose name after "Edición digital para CANON 60": one name
**Most important**
- [q76](docs/stakeholder/preguntas.html#q76) the only open point of the priority item PC-69 (several sources per play)
- [q66](docs/stakeholder/preguntas.html#q66) confirms 45 prologues in 33 plays on the wrong side (PC-23), then the corpus files change
- [q68](docs/stakeholder/preguntas.html#q68)/[q69](docs/stakeholder/preguntas.html#q69) numbering of every play: the section waits on both
- [q53](docs/stakeholder/preguntas.html#q53)-[q56](docs/stakeholder/preguntas.html#q56) kinds of relation and their English names, which PC-69's relations table needs
- [q75](docs/stakeholder/preguntas.html#q75) decides how far the indent work goes (62 files, 15,785 verses)

## Round trip
- PC-70 (indent) is mostly stale, see below; what remains is Word `{m}` and the Content-tab checkbox, and q75 for the typed stanzas
- PC-18: verse/prose label of 61 plays still unmarked in our corpus copies, waits on q23's answer
- PC-19: the original cast (`characters.actor`) is printed nowhere, waits on q28
- I did not re-read ida-y-vuelta.html's cells today

## Top 3 features (clear to implement, checked in code)
1. **PC-54 Note numbers in a shared line's lead**: a part after a noted part starts up to ~28px short on every output. `lib/playcode/play_content/split_verses.ex:~64` builds `lead` from `part.content` with no markers. Fix: print the markers as a plain `<sup>`, no id or link, in each renderer.
2. **PC-41 Word importer reads `document.xml` by regex**: it misses `<w:t>` text split by `<w:tab/>`/`<w:br/>`, and reads `<w:tabs>` settings into the text (2 lines in Le Juif de Malte). `lib/playcode/import/word_parser.ex:39,41`. Fix: parse with Saxy, as `TeiParser` does.
3. **PC-45 The admin import page writes each file twice**: preview costs as much as the import (4.2 s against 4.1 s). `lib/playcode_web/live/admin/import_live.ex:93` calls `preview_import/1`, which settles numbering at `lib/playcode/import/tei_import.ex:142`. Fix: `numbering: false` in the page, show the rule after the import. (The item offers two ways, so the owner may want to pick.)

Skipped as waiting: PC-1 (UV), PC-2 (choice between two fixes), PC-3 (no fix stated), PC-69 (q76), PC-23/PC-18/PC-19 (questions).

**Stale in backlog**: PC-70 says `TeiParser` and `TeiXml` ignore `rend="indent"`. They read it (`lib/playcode/import/tei_parser.ex:1719`) and write it (`lib/playcode/export/tei_xml.ex:1447`), and the play page, downloads and site print it (`play_text.ex:390`, `download.ex:362`, `static_site/components.ex:1073`). Left over: Word `{m}` and the checkbox. I did not confirm those two.

## Speed win
- `lib/playcode/catalogue.ex:541` (`with_all/2`) preloads `:statistic`, whose `data` is a large jsonb map, for every `Edition.load/1` (`lib/playcode/export/static_site/edition.ex:50`). The same row is read again at `edition.ex:67` through `Statistics.get_statistics/2`, and my grep found no reader of `play.statistic` in the site export.
- Change: drop `:statistic` from `with_all/2` (or from the static path). It removes one query and one jsonb decode per play built, about 400 per Generate, and deletes code. Measure by timing `Catalogue.get_play_with_all!/1` before and after in `mix run` over all plays.
- Risk: low. The admin may rely on the preload (`statistics_panel.ex:20` reads an assign `statistic`), so grep its callers first. I did not compile or run anything.
