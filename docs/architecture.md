# Architecture: files and routes

Where the code lives and which route does what. Moved from `CLAUDE.md` on 2026-10-10; the rules
for working in the code stay there. `mix phx.routes` lists the routes from the router itself.

## Project Structure

```
lib/
├── playcode/
│   ├── catalogue.ex                  # Play CRUD, search, listing context
│   ├── catalogue/
│   │   ├── play.ex                   # Core play schema (UUID PK)
│   │   ├── play_editor.ex            # Editors/reviewers
│   │   ├── play_source.ex            # Bibliographic sources
│   │   ├── paratext.ex               # Paratexts: texts before or after the text (CONTEXT.md)
│   │   └── revision.ex               # One change of a play's revision history (revisionDesc)
│   ├── play_content.ex               # Content management context (divisions, elements, characters)
│   ├── play_content/
│   │   ├── character.ex              # Dramatis personae
│   │   ├── division.ex               # Acts, scenes, prologues (self-referencing tree)
│   │   ├── element.ex                # Speeches, verse lines, stage directions, prose (self-referencing tree)
│   │   ├── element_character.ex      # Join table: element ↔ character (multi-speaker support)
│   │   ├── inline_markup.ex          # The <<…>> italics and <stage> markers
│   │   ├── split_verses.ex           # A split verse's parts out of order (the import preview's check and the Content tab's), and each later part's lead for every output
│   │   ├── note.ex                   # In-text notes: a gloss anchored at an offset in a line, speaker or heading; a variant of the critical apparatus is a note of type `variante`
│   │   └── note/reading.ex           # A variant's reading: its witnesses, text and own note (embedded in the note)
│   ├── statistics.ex                 # Compute & cache play statistics
│   ├── bibliography.ex               # Corpus-wide bibliography: entries, links, grouping and order
│   ├── bibliography/
│   │   ├── entry.ex                  # One work cited, shared by every play that cites it
│   │   ├── link.ex                   # A play's link to an entry (its volume, pages, note)
│   │   └── citation.ex               # The one renderer: segments, plain text, safe HTML
│   ├── witnesses.ex                  # A play's witnesses (S3): CRUD, order, the printed line, TEI id and type
│   ├── witnesses/
│   │   └── witness.ex                # One manuscript or early printing, with its siglum
│   ├── performances.ex               # A play's historical performances (S5): CRUD with company, cast and source in one write, the printed lines
│   ├── performances/
│   │   ├── performance.ex            # One staging: date and years, venue and its type, place, note, source's volume and pages
│   │   ├── cast_member.ex            # A cast row: actor and role
│   │   ├── company.ex                # A company, shared by every performance it gave
│   │   └── actor.ex                  # An actor, one per surname, forename and nickname
│   ├── activity_log.ex                   # Activity log context (log, list, count)
│   ├── activity_log/
│   │   └── entry.ex                  # Activity log entry schema
│   ├── statistics/
│   │   ├── metrics.ex                # Passages, characters, presence, divisions (pure)
│   │   └── play_statistic.ex         # Cached JSONB statistics per play
│   ├── accounts.ex                   # Invitations, login, sessions, deactivation
│   ├── accounts/
│   │   ├── user.ex                   # User schema (email, hashed_password, role, deactivated_at)
│   │   ├── user_token.ex             # Session and email tokens (session, invite, reset, change)
│   │   ├── admin_bootstrap.ex        # Reconciles ADMIN_EMAILS at boot
│   │   └── user_notifier.ex          # Email notification templates
│   ├── alignment.ex                  # Pairs a translation's speeches with its original's, for the comparison; stores nothing
│   ├── authz.ex                      # The only place that answers "may this user do that?"
│   ├── import/
│   │   ├── tei_parser.ex             # Reads a TEI-XML file into plain data, no database (handles UTF-16 files)
│   │   ├── tei_import.ex             # Writes what TeiParser read, in one transaction; the import preview
│   │   ├── word_parser.ex            # A premarked text ({p} {v} {ac}…) from a .docx or pasted: its draft, and the import that stores it
│   │   ├── word_draft.ex             # The rows a premarked text becomes, in memory, with its warnings and summary
│   │   ├── docx.ex                   # A .docx's word/document.xml, counted as it unpacks and refused past the size a play can have
│   │   ├── word_layout.ex            # A .docx's paragraphs with their layout: italics, tabs, indents, alignment
│   │   ├── layout_guesser.ex         # The rules that propose what each piece of an unmarked text is, from its layout
│   │   ├── syllables.ex              # A verse line's metrical syllables in Spanish, French and English
│   │   ├── measure_check.ex          # Doubts the sure verse of an unmarked text that does not hold the measure
│   │   ├── kept_review.ex            # A review of a text from Word as the browser keeps it, checked when it comes back
│   │   ├── piece.ex                  # A piece of a text from Word, and its kinds with their tags
│   │   ├── text_from_word.ex         # A text from Word as pieces, premarked or typed with no tags: the rules' proposal, corrections, the premarked text it comes to
│   │   ├── piece_draft.ex            # The draft the pieces make, told back on them: warnings, errors, verse numbers, split-verse leads
│   │   ├── original_rows.ex          # The original's item beside each piece of a translation, scene by scene (the Original tab)
│   │   ├── filemaker_xml.ex          # FMPXMLRESULT reader (one FileMaker table)
│   │   ├── bibliography.ex           # S4's one-time FileMaker bibliography import
│   │   ├── filemaker_plays.ex        # FileMaker's records Playcode lacks, created as plays without a text
│   │   └── witnesses.ex              # S3's one-time FileMaker witness import
│   │   ├── places.ex                 # S9b's FileMaker places of action; its place rules serve any T10 link
│   │   └── performances.ex           # S5's one-time FileMaker performance import: the plan, the hand list of works, the write
│   └── export/
│       ├── tei_xml.ex                # Generate TEI-XML from DB
│       ├── download.ex               # The HTML/PDF and EPUB downloads' front matter and outline, in either format
│       ├── html.ex                   # Standalone HTML document export: page, CSS and script around Download
│       ├── pdf.ex                    # PDF via ChromicPDF (headless Chrome)
│       ├── pdf_cache.ex              # Each play's PDF rendered once per version, kept on the volume
│       ├── epub.ex                   # EPUB 3 generation via BUPE, the same bytes for the same play: the preview's download and the static site's CODE.epub
│       ├── note_markup.ex            # Italics and note references for the HTML/PDF and EPUB downloads
│       ├── site_builder.ex           # The one process that writes and ships the admin's site
│       ├── play_change_listener.ex   # Relays Postgres's play_changed notifications to the export page and the play's topic
│       └── static_site.ex            # Static site orchestrator
│           ├── edition.ex            # One play prepared: pages, anchors, refs, split-verse ghosts
│           ├── comparison.ex         # A derived play beside its original: sync keys, pairs, the inlined script
│           ├── pages.ex              # embed_templates "pages/*" → HTML strings
│           ├── components.ex         # Shell, rail, play text, charts, catalogue entry
│           ├── bilingual.ex          # t/tp/ta/tpc: the interface in Spanish and English at once
│           ├── search.ex             # Normaliser + full-text index writer
│           ├── records.ex            # The record index, search/records.js: each published play's record fields
│           ├── fingerprint.ex        # One hash of the code, assets and settings the pages are built with
│           └── deployer.ex           # Pushes the site to a git branch, then tells the publish server to fetch it
└── playcode_web/
    ├── router.ex
    ├── user_auth.ex                  # Auth plugs & LiveView on_mount hooks (delegates to Authz)
    ├── play_labels.ex                # Translated play metadata vocabularies (historical_time, …)
    ├── live/
    │   ├── play_show_live.ex         # Preview: /plays/:code - play text, stats, notes
    │   ├── play_compare_live.ex      # Preview: /plays/:code/compare - a play beside its family
    │   ├── current_path_hook.ex      # Assigns :current_path for sidebar highlighting
    │   ├── play_sections_hook.ex     # Assigns :play_counts for the play's sections in the sidebar
    │   ├── user_accept_invite_live.ex # /users/accept-invite/:token
    │   ├── user_login_live.ex        # /users/log-in
    │   ├── user_settings_live.ex     # /users/settings (email, password, active sessions)
    │   ├── user_forgot_password_live.ex
    │   ├── user_reset_password_live.ex
    │   └── admin/
    │       ├── play_list_live.ex     # Admin: /admin/plays - manage plays
    │       ├── play_form_live.ex     # Admin: /admin/plays/new|:id/edit
    │       ├── play_detail_live.ex   # Admin: /admin/plays/:id - detail + exports
    │       ├── play_text_live.ex     # Admin: /admin/plays/:id/text - Text from Word: a .docx or pasted text as pieces, reviewed and imported
    │       ├── play_text_row.ex      # One row, streamed by the page: the piece with its tag, the Reading view or Original cell, the editor
    │       ├── import_live.ex        # Admin: /admin/plays/import - TEI file import
    │       ├── activity_log_live.ex  # Admin: /admin/activity-log - activity audit log
    │       ├── export_site_live.ex   # Admin: /admin/export - static site generation UI
    │       ├── play_compare_live.ex  # Admin: /admin/plays/:id/compare - side-by-side comparison; ?view=pairs the pair review
    │       ├── play_bibliography_live.ex # Admin: /admin/plays/:id/bibliography - a play's bibliography
    │       ├── play_content_editor_live.ex # Admin: /admin/plays/:id/content - a play's text: events, state, the tab bar
    │       ├── content_editor/           # Its tabs' templates and modal forms, one module per tab, plus the pieces they share
    │       ├── notes_component.ex        # The note editor inside the content editor's modals
    │       ├── play_statistics_live.ex   # Admin: /admin/plays/:id/statistics - the statistics panel and Recompute
    │       ├── play_notes_live.ex        # Admin: /admin/plays/:id/notes - a play's notes, edited in place
    │       ├── play_witnesses_live.ex    # Admin: /admin/plays/:id/witnesses - a play's witnesses
    │       ├── play_performances_live.ex # Admin: /admin/plays/:id/performances - a play's performances, cast, renames, source
    │       ├── place_picker.ex           # The place search and state select, shared by the Places and Performances tabs
    │       ├── entry_fields.ex           # A bibliography entry's inputs, shared by the Bibliography and Performances tabs
    │       └── user_list_live.ex     # Admin: /admin/users - user management
    ├── controllers/
    │   ├── user_session_controller.ex # Login/logout session handling
    │   └── admin/
    │       ├── export_controller.ex  # Download endpoints for TEI/HTML/PDF/EPUB
    │       └── play_text_controller.ex # The old premarked and unmarked pages' redirects to Text from Word
    └── components/
        ├── admin_components.ex       # The admin's parts: page, page_header, card, field_list, count_tile, state_band
        ├── play_text.ex              # Play text rendering (speeches, verses, stage dirs)
        └── statistics_panel.ex       # Modern stats visualization (cards, bar charts)
```

## Routes

Playcode has no public pages: the published static site is the catalogue (decided 2026-11-12).

- `GET /` - Redirects a signed-in user to `/admin/plays`, anyone else to the log-in page

### Preview (requires `:preview_plays`, i.e. any active researcher or admin)
- `GET /plays/:code` - A play as the published site will show it (text, statistics and, for a play with notes, notes views), draft or complete: the admin's "Vista previa"
- `GET /plays/:code/compare` - The play beside its translations and original
- `GET /export/:id/tei|html|pdf|epub` - The play's downloads

### Authentication
- `GET /users/accept-invite/:token` - Set a password on an invited account, then log in
- `GET /users/log-in` - Login (redirects if already logged in)
- `POST /users/log-in` - Create session
- `DELETE /users/log-out` - Destroy session
- `GET /users/settings` - Password and active sessions (requires an active account). The email address is shown read-only: only an admin can change it
- `GET /users/reset-password` - Forgot password
- `GET /users/reset-password/:token` - Reset password form

### Admin (requires `:view_admin`, i.e. any active researcher or admin)
- `GET /admin/plays` - Play management list
- `GET /admin/plays/new` - Create play
- `GET /admin/plays/:id/edit` - Edit play metadata
- `GET /admin/plays/:id` - Play detail (structure, stats, export buttons)
- `GET /admin/plays/import` - Import TEI-XML files (file upload; bulk server-side import is `mix playcode.import.tei`)
- `GET /admin/activity-log` - Activity audit log with filters (`:view_activity_log`)
- `GET /admin/users` - Invite, deactivate, reactivate, force logout, change role (`:manage_users`)
- `GET /admin/export` - Static site generation UI (`:deploy_site`)
- `GET /admin/export/preview/*path` - Browse the built `_site/` before deploying; redirects to `/admin/export` when nothing is built (`:deploy_site`)
- `GET /admin/dashboard` - LiveDashboard (`:view_dashboard`)
- `GET /admin/places` - Corpus-global gazetteer: places, their names, hierarchy and authority links (`:manage_places`)
- `GET /admin/plays/:id/text` - Text from Word, for a draft play: drop the .docx, premarked or typed with no tags (the tags found decide, a switch reads it the other way), or paste the text; one row per piece, the rules' doubts and the import's warnings marked, walked with Next and corrected in place, beside the Reading view (verse numbers as the import stores them) or, for a translation, its original; Go to, bookmarks and folding for a long play; then "Import and replace the text". The review lives in the browser until the import; an unmarked review writes one activity-log entry with its corrections. A complete play is sent back to its page
- `GET /admin/plays/:id/premarked`, `GET /admin/plays/:id/unmarked` - The two pages Text from Word replaced; they redirect to it
- `GET /admin/plays/:id/places` - The play's place index: role, order, notes (`:manage_places`)
- `GET /admin/plays/:id/statistics` - The play's statistics as the site draws them (figures, metrical synopsis, characters, who shares the stage), with the computed date and Recompute
- `GET /admin/plays/:id/notes` - A play's in-text notes in reading order: filter by type, words or no term; edit type, word, term and text in place; delete; open the line in Content (`?element=`/`?division=` opens its modal), where notes are added (`:edit_content`)
- `GET /admin/plays/:id/bibliography` - A play's bibliography: new, edit (with a warning on a shared entry), add an existing entry, remove, filter (`:manage_bibliography`)
- `GET /admin/plays/:id/witnesses` - A play's witnesses: add, edit, reorder, delete, previewed as printed (`:view_admin`)
- `GET /admin/plays/:id/performances` - A play's performances: add, edit, delete; the cast; a company or actor renamed for every performance; the source picked, entered or corrected for every play (`:view_admin`)
- `GET /admin/plays/:id/export/tei` - Download TEI-XML
- `GET /admin/plays/:id/export/html` - Download HTML
- `GET /admin/plays/:id/export/pdf` - Download PDF
- `GET /admin/plays/:id/export/epub` - Download EPUB

## Key Decisions

- **TEI Import first**: Primary data entry via XML import, not manual forms
- **ChromicPDF for PDF**: Reuses the HTML export via headless Chrome, so PDF looks identical to the website
- **Saxy for XML**: SAX-style streaming parser; uses `Saxy.SimpleForm` to parse into tree
- **UUID primary keys**: All tables use `binary_id` for eventual distributed deployment
- **JSONB statistics**: Cached stats stored as a JSON blob, recomputed on demand
- **A play's text is known from `auto_form`**: the form Playcode works out from the elements on every import and content edit is nil when the play has no verse line and no line of prose; `Play.has_text?/1` reads it, and every output that needs a text asks it (design `docs/superpowers/specs/2026-11-17-plays-without-text-and-record-search-design.md`, 7.1)
- **The Word preview is the import**: `WordDraft` builds a premarked text's rows in memory, with their ids, once; Text from Word reads its warnings, errors and verse numbers back onto the pieces (`PieceDraft`), and `WordParser.import_content/2` inserts those same rows, so the review cannot drift from what is stored. A row the changesets refuse is an error and stops the import; everything else is a warning on its piece
- **One list of pieces, whatever the file**: `LayoutGuesser` (a port of the rules measured in `tmp/guessing/`, held to them by a parity script) proposes a kind for each piece of a text typed with no tags; a premarked text's tags make sure pieces, and its untagged lines take the rules' proposal. Either way the reviewed pieces come to one premarked text (`TextFromWord.premarked/1`, which gives a premarked file back unchanged), and that text is what the import reads. The page draws its own rows so a click, a doubt, a warning and the editor stay tied to a piece; the Reading view prints each row as the play page would, from the draft
- **Self-referencing trees**: Both divisions and elements use `parent_id` for hierarchy
- **bcrypt authentication**: Standard Phoenix auth pattern with session tokens and password reset; accounts arrive by invitation, so accepting the invite replaces a separate confirmation step
- **One authorization seam**: two roles (`:admin`, `:researcher`) but every access decision goes through `Playcode.Authz.can?/3`, which already takes the resource — per-play scoping becomes one extra clause instead of a rewrite
- **Admin identity in config, not the UI**: `ADMIN_EMAILS` is reconciled at boot, so a compromised admin session cannot strip its co-admins or lock the owner out
- **One render pass per kind of output, not one shared "reading view"**: the facts several outputs read are one function each already (`SplitVerses.leads/1`, `Element.shared_lines?/1` and its kin), and the others serve one output's own feature (the site's "aparte" margin, `Edition.aside_starts/1`, and its stage-directions page). A module computing them all for every output was weighed on 2026-11-04 and left: deleting it would put each caller back to the same one line. The downloads share `Export.Download`; the inline markers' syntax lives in `InlineMarkup` alone
