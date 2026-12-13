# Playcode daily brief, 2026-12-13 (main @ d30bb49)

Current focus: none.

## 21 of 76 questions open
**5 easiest** (one fact or a yes/no)
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid's date, 1637 or 1660: one fact; PC-69 (several sources per play) waits on it.
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 hidden stage directions: show them or not.
- [q72](docs/stakeholder/preguntas.html#q72) Translation links to the original's RoleCall chart: yes/no.
- [q68](docs/stakeholder/preguntas.html#q68) Which word goes before a cited number: one word.
- [q54](docs/stakeholder/preguntas.html#q54) English names of the kinds of relation: a list to correct.

**5 most important**
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays wait on it (backlog C1).
- [q76](docs/stakeholder/preguntas.html#q76) Le Cid: closes the open part of PC-69, the top "Next" item.
- [q68](docs/stakeholder/preguntas.html#q68) / [q69](docs/stakeholder/preguntas.html#q69) Citing and re-counting numbers: the Numbering section waits on both (16 hand-numbered plays).
- [q28](docs/stakeholder/preguntas.html#q28) Original cast shown to readers: decides PC-19; the data is stored but printed nowhere.
- [q53](docs/stakeholder/preguntas.html#q53)-[q56](docs/stakeholder/preguntas.html#q56) Kinds of relation: the "Relations between plays" section waits on them.

## Round trip
- PC-70: a stanza's first verse indent (15,785 `rend="indent"` in 62 files): Word `{m}` and the editor cannot set it.
- PC-19 / q28: the original cast is exported and imported, but no output prints it.
- ida-y-vuelta: revision history (307 files) and the text's source (Canon 60 etc., 152 plays, q24) are in the TEI but not on the page, downloads or site.
- ida-y-vuelta: HTML typed into the text is still shown as text in 4 plays (Spanish Tragedy family); genre, places in the text and scene settings are not imported.

## Top 3 features (clear to implement, checked in code)
1. **PC-70 Indent a stanza's first verse** (decided 2026-12-10): a stanza from Word is never indented; the editor offers `rend` as free text (`content.ex:690-693`; `word_parser.ex:115` handles `{m}` with no `rend`). Fix: `{m}` sets `rend="indent"` on the first verse; a checkbox on verse lines.
2. **PC-41 Word importer reads `document.xml` with regexes**: `<w:t>` split by `<w:tab/>`/`<w:br/>` is lost, `unescape_xml/1` (`word_parser.ex:27-33`, `:39-42`) decodes `&amp;` first, so `&amp;lt;` becomes `<`. Fix: parse with Saxy SimpleForm.
3. **PC-45 The import page writes each file twice**: `import_live.ex:93` calls `preview_import(path)`, whose numbering rule writes the whole file in a rolled-back transaction (4.2 s against 4.1 s). Fix: pass `numbering: false` and show the rule after the import.

Stale in backlog: none found. Skipped as not clear: PC-2 and PC-40 (an either/or), PC-42, PC-43 (asked of the owner).

## Speed win
- `lib/playcode/statistics.ex:94` and `statistics/metrics.ex:300,306,329`: the words of every spoken line are counted twice by `Metrics.words/1` (a regex scan per line), once for the play total and again per character.
- Change: count each item once, keep the count in the item (or sum the characters' counts for the total) and reuse it.
- Gain: about half the regex scans in a play's statistics; measure with `:timer.tc(&Statistics.compute/1)` on Hamlet (about 4,000 lines) and a full Generate on Fly.
- Risk: the total must still include lines with no character, so test it against the old figure on the corpus.
