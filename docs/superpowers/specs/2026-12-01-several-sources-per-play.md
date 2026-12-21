# Several sources per play (PC-69)

The issue to build, from the lead researcher's request and answers of 2026-11-30 and 2026-12-01.
The design and the plan follow this file; the wider study of relations (their attributes, the new
kinds) stays in PC-26.

## The request

In the play's metadata, *Relación de obras* must hold more than one *Tipo de relación* with its
*Obra original*, renamed *Obra fuente*. A search of the catalogue must find *Le Cid* both as a
source and as an adaptation: "obras francesas" (with "siglo XVII", say) finds it, and so does
"adaptaciones francesas".

## The case: Le Cid

| Play | Language | Relation |
|---|---|---|
| EMOTHE0625 *Las mocedades del Cid (I)*, Guillén de Castro | es | a source |
| EMOTHE0807 *Le Cid*, 1637, Corneille (no text) | fr | an adaptation of 0625 (2026-12-02); a source |
| EMOTHE0008 *Le Cid*, 1660, Corneille | fr | a later version of 0807; an adaptation of 0625 |
| EMOTHE0028 *The Cid*, Roscoe, 1896 | en | a translation of 0008 |
| EMOTHE0143 *Il Cid* | it | a translation of 0008 |
| *Ximena; or, The Heroic Daughter*, Colley Cibber, 1712, published 1719 (no text, not in Playcode yet) | en | an adaptation of 0008 |

0008 has two sources, which one `parent_play_id` and one `relationship_type` cannot hold. Both
*Le Cid* texts adapt *Las mocedades* (its "hipotexto", in the researcher's word), so 0008 reaches
0625 directly and through 0807: two paths in a family may meet at one play. The team's answers:

- **0625, not 0141, is Le Cid's source** (2026-12-01; in question again since the researcher's email
  relayed on 2026-12-21, see *Open*). 0141 is the same play entered twice: FileMaker filed it as
  an adaptation of *Le Cid* by mistake (corrected to an original in `FilemakerSync`'s
  `@corrected_originals`), so the researcher made a new record, 0625. The two texts differ in length
  (5,102 elements against 5,401 on dev): compare them before 0141 is archived.
- **0008 is the later text and the principal one.** Corneille revised his 1637 play in 1660; the
  revision is the more widely read, so FileMaker made it the principal. Whether the two are one work
  or two is left aside: the relation records that 0008 is a version of 0807. Today's `version`
  (question 40) means a later version that is *not* the principal, so "is a version of" says only
  which text is later.
- **Intra- or interlingual follows from the two plays' languages** (fr/fr, es/fr), never stored, as
  PC-26 already says.
- **A version** is a revised text of the same work, usually by its author, usually in its language.
  **An adaptation** is a new work made from another's (Corneille from Guillén de Castro). **A
  translation** keeps the structure and the sense and changes the language. Which kind applies is the
  editor's choice; Playcode records it.

## What to build

1. **A play has a list of sources, each with its kind.** A table of relations (the derived play, its
   source, the kind) in place of `parent_play_id` and `relationship_type`, the existing pairs moved
   into it. The form's *Relación de obras* becomes a list of *Obra fuente* with a *Tipo de relación*
   each, rows added and removed; not two fixed fields. The source side is never typed: a play's page
   and form list its derived plays from the other plays' rows.
2. **"Obra fuente" replaces "original"** in the catalogue's *Tipo* filter, the only kind of its own
   the team wants there (2026-12-01): a text of a play of the period from which translations or
   adaptations derive, whether or not those are in EMOTHE. A play's kinds in `search/records.js`
   (`k`) become a list: the kinds of its own relations, plus *obra fuente* when it has no source or
   when another play names it as one. *Le Cid*: adaptation, version, obra fuente. The catalogue's
   `list` match accepts a list, and the filter's counts count a play under each of its kinds. The
   form's label *Obra original* becomes *Obra fuente*.
3. **"Idioma original" becomes the languages of a play's direct sources** (`o`, today the language
   of the family's head, `roots[play.id].language`), a list like `k`; a play with no source keeps
   its own. Decided 2026-12-01: the filter asks what a play was translated or adapted from, so *The
   Cid* is French (from *Le Cid*), not Spanish too (*Le Cid*'s own source). It changes plays down a
   chain: Rotrou's adaptation's Spanish translation (0728) goes from Spanish to French.
4. **Families are graphs, not trees.** Everything that walks one parent changes:
   `Catalogue.Families.root_ids/1`, `StaticSite`'s `families/1` and `relatives/3` (which plays
   Generate re-exports when a relation changes: a play missed there is a tracking bug),
   `Catalogue.list_plays_grouped/1` (shows one level today, so 0028 and 0143 would vanish under 0625
   → 0008), `PlayComparison.build_family/2`, `Alignment.paired?/1` (a translation pairs with its
   translation-kind source), `Catalogue.original_code/1` and the pending original code, the Word and
   PDF downloads' "translation of" line. A cycle (hand-edited data) must not loop.
5. **The TEI file carries every relation** (`CLAUDE.md`, *The TEI file is a complete copy of a
   play*): today one `<title type>` on the main title and one `<relatedItem type="original">`. Decided
   2026-12-21 (question 78): one `<textDesc>` per source in the `<profileDesc>`, its `<derivation>`
   giving the kind in `type` and the source play's code in `source`
   (`<derivation type="adaptation" source="EMOTHE0625"/>`). TEI requires the seven other elements of
   a `<textDesc>`, in order, but they may be empty. The kind is no longer written in `<title>`; files
   in the old form are still read. `complete_copy_test.exs`
   compares the relations, `docs/tei-mapping.md` gets its line, `ida-y-vuelta.html` its row.
6. **The rest a new table with a `play_id` needs**: the `play_row_changed()` trigger (a relation
   also changes the *source's* pages, which list their derived plays), `docs/schema.md`, the
   platform-owned rule of a re-import (`@platform_owned`), `FilemakerSync` writing relations rather
   than the two columns, and the access rule for ids from the browser (a source picked in the form is
   resolved through a getter, as the play's other tabs do).

## The data, once built

- 0807: an adaptation of 0625.
- 0008: an adaptation of 0625 and a version of 0807; `@corrected_originals` (or what replaces it)
  holds both, or a FileMaker re-run puts the old family back.
- A record without text for Cibber's *Ximena*, an adaptation of 0008 (question 57 allows it).
- 0141 and 0625: which is the source, and whether the other is archived, waits for the researcher
  (*Open*). Compare the two texts before archiving either. The rows above follow the answer of
  2026-12-01.
- 0008's and 0807's composition dates, which dev lacks: without one a date filter skips the play.

## Done when

On a generated site, the catalogue finds *Le Cid* (0008) under *Idioma: francés*; under *Idioma:
francés* with a date in the 17th century; under *Idioma: francés* and *Tipo: adaptación*; and under
*Tipo: obra fuente*. 0625's and 0807's pages list 0008 among their derived plays, 0008's lists both
sources and its derived plays, and exporting the family to TEI and importing it into an empty
database brings every relation back.

## Open

- **0141 or 0625 as the source of 0008 and 0807.** The answer of 2026-12-01 said 0625, and that 0141
  was filed by mistake. The email relayed on 2026-12-21 names 0141 as the source and keeps 0625 for
  translations to come. Asked of the researcher; nothing is linked or archived until the answer.
- **The values in `<derivation>`** (question 78): whether `type` says what this play is and `source`
  which play it comes from, so an original has no `source`; whether "versión posterior" and
  "traducción libre" join the list; what tells `translation-adaptation` from `adaptation`.
- **0008's date**: 1637, 1660 or the span: question 76 in `docs/stakeholder/preguntas.html`. Either
  year is in the 17th century, so the search above holds whichever.

Decided: **"principal" is not stored** (2026-12-01). FileMaker had a principal per family; with
sources and derived plays listed one step each way, no page needs a family head.

Out of scope, in PC-26: the relation's attributes (adaptation or appropriation, transformation or
imitation, historical or modern; questions 55, 56), the new kinds (free translation, partial
adaptation, borrowings) and their English names (question 54).
