# Playcode daily brief, 2026-12-04 (cc8ec30)

Current focus: none.

## 21 of 76 questions open ([preguntas](docs/stakeholder/preguntas.html))
**Easiest** (one fact or a yes/no):
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show or not? One yes/no.
- [q72](docs/stakeholder/preguntas.html#q72) Translation links to the original's RoleCall chart? Yes/no.
- [q70](docs/stakeholder/preguntas.html#q70) Genders a character may have: proposal is woman, man, X; confirm.
- [q75](docs/stakeholder/preguntas.html#q75) Indent the first verse of every stanza? Yes/no.
- [q13](docs/stakeholder/preguntas.html#q13) Who replaces Jodelle on 11 witnesses? One name.

**Most important** (what each unblocks):
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date (1637/1660): last open point of PC-69, the priority item.
- [q66](docs/stakeholder/preguntas.html#q66) List of 45 prologues on the wrong side: all of PC-23 (C1) waits on it.
- [q75](docs/stakeholder/preguntas.html#q75) Indent: PC-70 is a round-trip loss in 62 files (15,785 verses); a re-export would erase the indents.
- [q68](docs/stakeholder/preguntas.html#q68) / [q69](docs/stakeholder/preguntas.html#q69) Citation word and re-count of hand-numbered plays: the whole Numbering section waits.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast? PC-19: `characters.actor` is stored and printed nowhere.

## Round trip (backlog PC-70, PC-18, PC-19, PC-34..39)
- PC-70 `<l rend="indent">`: `TeiParser` and `TeiXml` ignore it; indents lost on import (waits on q75).
- PC-19 original cast stored, edited, written to TEI, printed nowhere (q28).
- PC-34 `<code>` holds literal HTML shown as text: 1,211 in 7 plays (Hamlet 1,022).
- PC-38 `sp@who` naming no cast role: 2,508 references in 29 plays lose their character and statistics.

## Top 3 features (clear to implement, verified in code)
1. **PC-69 Several sources per play** (`docs/superpowers/specs/2026-12-01-several-sources-per-play.md`). *Le Cid* cannot be both a version of 0807 and an adaptation of 0625: one `parent_play_id` only (`lib/playcode/catalogue/play.ex:81`, 10 more modules read it). Fix: a table of relations replacing `parent_play_id`/`relationship_type`, form list, *obra fuente* filter, TEI. Only q76 (a date) is open.
2. **PC-41 Word importer reads `document.xml` by regex.** A `<w:t>` split by `<w:tab/>`/`<w:br/>` is lost and only 5 entities decode (`lib/playcode/import/word_parser.ex:27-42`). Fix: Saxy SimpleForm, as `TeiParser` does.
3. **PC-40 Import page's warnings column is dead.** `validation_warnings = []` is hardcoded (`lib/playcode_web/live/admin/import_live.ex:172`), so staff never see schema problems. Fix: fill it from `TeiValidator` (or drop the column).

Stale in backlog: none found among those checked (PC-2, PC-3, PC-42..45 not verified, budget).

## One speed win
- `lib/playcode/export/static_site/edition.ex:50,67` + `lib/playcode/catalogue.ex:541`: `Edition.load` preloads `:statistic` through `get_play_with_all!`, then `Statistics.get_statistics/2` (`statistics.ex:28-46`) reads `content_version` and the statistic row again.
- Change: pass the already-loaded `play.statistic` and `play.content_version` to `get_statistics` (or drop the redundant preload for the page paths).
- Faster: 2 queries fewer per play, and the statistic's JSON is fetched once instead of twice, across every play of a Generate; small per play (a few ms on Fly), measure the query count with Ecto telemetry over one `Edition.load`.
- Risk: low; keep the `content_version` staleness check so a play edited mid-load is still flagged (its comment at `edition.ex:47`). Differs from yesterday's `edited_count/1`.
