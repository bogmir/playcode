# Playcode brief, 2026-12-15 (cb4ba2d)

## 20 of 76 questions open (focus: none)
**Easiest**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid, 1637 or 1660 - one date, and PC-69 (priority) needs it
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast? - yes/no, backs PC-19
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions - yes/no
- [q72](docs/stakeholder/preguntas.html#q72) Translation links to original's RoleCall chart - yes/no
- [q54](docs/stakeholder/preguntas.html#q54) English names of the relation kinds - correct our list

**Most important**
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid date - unblocks the priority PC-69 (several sources per play)
- [q53](docs/stakeholder/preguntas.html#q53)/[q55](docs/stakeholder/preguntas.html#q55)/[q56](docs/stakeholder/preguntas.html#q56) Relation kinds (version/original, transform/imitate, adaptation/appropriation) - shape PC-69's relations table
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side - 45 texts in 33 plays; whole PC-23 section waits
- [q68](docs/stakeholder/preguntas.html#q68)/[q69](docs/stakeholder/preguntas.html#q69) Citation word and 16 hand-numbered plays - the Numbering section waits
- [q14](docs/stakeholder/preguntas.html#q14) Two Pyrame et Thisbé editions, plays with no text - corpus content/publishing

## Round trip (cells short of "yes")
- PC-19 original cast: stored and exported, printed nowhere (q28)
- PC-18 verse/prose form: 61 plays "mixed" in Playcode, still labelled `verso` in corpus copies (q23)
- Where the text came from (152 plays), revision history (310 files), verse forms (255): in TEI, not on the play page/site
- HTML typed into text: 4 plays (Spanish Tragedy family) still show `<sup>` as text (PC-34)

## Top 3 features (verified in code)
1. **PC-41 Word importer reads `document.xml` with regexes** - text split by `<w:tab/>`/`<w:br/>` is lost, `<w:tabs>` leaks into lines. `word_parser.ex:39-42` (`unescape_xml` :27). Fix: parse with Saxy.
2. **PC-42 Word import collides in position with kept paratexts** - ties sort by random id. `word_parser.ex:936` deletes only `origin: "word"` ones, imports from 1. Fix: renumber kept ones after.
3. **PC-45 Import page writes each file twice** - preview costs as much as import (4.2 s vs 4.1 s). `import_live.ex:93` calls `preview_import(path)`; `tei_import.ex:181-183` supports `numbering: false`. Fix: skip it on the page or derive the rule from the parsed file.

Skipped: PC-69 (q76), PC-1 (UV), PC-2 (choice of fixes), PC-40 (fill or drop), PC-43 (asked of owner).
**Stale in backlog:** none found.

## Speed win
- `lib/playcode/export/static_site/search.ex:131-146` (`write_play`): per play, a `flat_map` of `{word, {line, flag}}` tuples, then two `group_by` passes and a `Map.new`.
- Change: fold the words straight into a `%{shard_key => %{word => [lines]}}` map with one `Enum.reduce`, computing `shard_key` once per distinct word, not once per occurrence.
- Gain: fewer intermediate tuples/lists on a 1 vCPU box, maybe 10-20% of `write_play` (182 ms on The Alchemist, per history.md), x ~390 plays; time `Search.write_play/2` on a long play before/after.
- Risk: low; shard output order must stay sorted (the search tests and fingerprint rebuild would show it). Unmeasured guess; not yet profiled.
