# Playcode brief, 2026-12-02 (cc8ec30)

## 21 of 76 questions open
**Easiest** (one fact or a choice):
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or not, yes/no
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date: 1637 or 1660, one fact
- [q70](docs/stakeholder/preguntas.html#q70) Genders a character may have: pick a list
- [q75](docs/stakeholder/preguntas.html#q75) Indent the first verse of each stanza: yes/no
- [q72](docs/stakeholder/preguntas.html#q72) Link translations to the original's RoleCall chart: yes/no

**Most important** (unblock work):
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date: last open point of PC-69, the lead researcher's priority
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: gates PC-23 (45 texts, 33 plays)
- [q75](docs/stakeholder/preguntas.html#q75) Indented verses: PC-70 would otherwise erase 15,785 indents from the corpus on the next export
- [q68](docs/stakeholder/preguntas.html#q68)/[q69](docs/stakeholder/preguntas.html#q69) Citation word and recount of 16 hand-numbered plays: the Numbering section
- [q28](docs/stakeholder/preguntas.html#q28) Original cast visible: PC-19 and the cast-list output

## Round trip
- PC-70 indented verse (`<l rend="indent">`): 62 files, 15,785 lines lost on import; export would erase them (wants q75)
- PC-19 original cast (`characters.actor`) written back but printed nowhere (q28)
- PC-18 mixed form: 61 plays' `verso` label not read back; waits on q23 follow-up

## Top 3 features (clear to implement, verified in code)
1. **PC-69 Several sources per play**: Le Cid cannot be found as an adaptation and as an obra fuente; no relations table exists (latest migration 20261202120000). Design is in `docs/superpowers/specs/2026-12-01-several-sources-per-play.md`; only q76's date is open, and it does not block the table. Fix: a relations table replaces `parent_play_id`/`relationship_type`, plus form, filter and TEI.
2. **PC-40 Import page warnings never filled**: the column always shows nothing (`lib/playcode_web/live/admin/import_live.ex:172`, `validation_warnings = []`). Fix: fill it from `TeiValidator`, or drop the column.
3. **PC-41 Word importer reads document.xml with regexes**: text split by `<w:tab/>` or `<w:br/>` is missed (`lib/playcode/import/word_parser.ex:39,41`). Fix: parse with Saxy as `TeiParser` does.

Stale in backlog: none found among the candidates read. (PC-43 also holds: no ActivityLog in `word_parser.ex`.)

## One speed win
- `lib/playcode/export/static_site/edition.ex:426-427` `scene_page/2` does a linear `Enum.find` over all pages, called per scene from `components.ex:371`.
- Change: build a `scene_id => page` map once in `Edition.load` and use `Map.get`.
- Faster: per-play cost drops from O(scenes x pages) to O(scenes). Small for a play with fewer than 100 pages, so expect milliseconds. Measure with `:timer.tc` around one `Components` render for the largest play.
- Risk: low. A scene on a shared division page must still return nil.
- Skipped: `Fingerprint.translations` is already cached in persistent_term, and PC-45 (preview writes the file twice) is already in the backlog.
