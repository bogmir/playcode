# Playcode daily brief 2026-12-31 (main @ c0abf41)
Focus: none.

## 25 of 87 questions open (docs/stakeholder/preguntas.html)
**5 easiest**
- [q13](docs/stakeholder/preguntas.html#q13) Jodelle's 11 witnesses: one fact, whom to name instead.
- [q54](docs/stakeholder/preguntas.html#q54) Relation kinds in English: a list to correct.
- [q70](docs/stakeholder/preguntas.html#q70) Genders: pick the words (woman / man / X / group).
- [q7](docs/stakeholder/preguntas.html#q7) The Rover's 40 stage directions: yes or no.
- [q72](docs/stakeholder/preguntas.html#q72) RoleCall link for translations: yes or no.

**5 most important**
- [q66](docs/stakeholder/preguntas.html#q66) Prologues on the wrong side: 45 texts in 33 plays; blocks PC-23 and the corpus-file corrections.
- [q76](docs/stakeholder/preguntas.html#q76) Date of Le Cid: the last open point of PC-69, the priority item.
- [q53](docs/stakeholder/preguntas.html#q53) Which "version" plays are originals: the relations model (PC-26/PC-31) waits on it.
- [q69](docs/stakeholder/preguntas.html#q69) Recount 16 hand-numbered plays: PC-24/PC-25, corpus-wide numbering.
- [q28](docs/stakeholder/preguntas.html#q28) Show the original cast: PC-19, touches the site, play page and downloads.

## Round trip
- Table ida-y-vuelta: 275 cells yes, 10 partial, 15 no, 22 todo; every "No" I sampled is a note-20/18/28 row (original provenance such as Canon 60 on 152 plays: q24; others).
- PC-19 actors of the original cast: stored and exported, printed nowhere (q28).
- PC-18 form (verse/prose/mixed): 61 plays "mixed" in dev, their corpus files still say verse (q23).
- PC-25 corpus copies keep the old numbers of 33 settled plays; a forced re-import makes them Manual again.

## Top 3 features (clear to implement, verified)
1. **PC-28 Log marking a play complete/draft**: today nobody can tell who published El Adonis (EMOTHE0439). `lib/playcode_web/live/admin/play_detail_live.ex:64-72` calls `Catalogue.update_play_from_form/2` and logs nothing (other events call `LiveHelpers.log_activity`, e.g. :53). Fix: add the log call on `{:ok, _}`.
2. **PC-29 An emphasised "aside" in a stage direction is refused**: the whole file of EMOTHE0398 fails to import. `<emph>aside</emph>` stores as `<<aside>>`, which `lib/playcode/play_content/element.ex` (aside markers, ~l.38-130; changeset check) reads as a marker. Fix: the marker test must skip `<<…>>`.
3. **PC-40 Dead warnings column on the import page**: `lib/playcode_web/live/admin/import_live.ex:172` hard-codes `validation_warnings = []`, so the column never shows anything. The item states two options (fill from TeiValidator, or drop the column), so it is the weakest of the three: pick one first. PC-42/43/44 were not verified (budget).
Stale in backlog: none found.

## Speed win
- `lib/playcode/export/static_site/edition.ex:393` (via `lib/playcode/play_content/inline_markup.ex:370`): `InlineMarkup.stages/1` runs a lazy-quantifier `Regex.scan` over every non-stage element's content, and most lines hold no stage.
- Change: `def stages(text) when is_binary(text)`: return `[]` unless `String.contains?(text, "<stage")` before scanning (same for `stage_count/1`).
- Gain: a binary substring search is far cheaper than the PCRE scan with its negative lookahead; about 1.3M lines in the corpus, so expect a few seconds off a shared-CPU Generate; measure with `:timer.tc(fn -> Edition.load(play) end)` on one play, before and after.
- Risk: low, same output; different place from the last brief (search.ex shard_key).
