defmodule Playcode.Catalogue.Play do
  @moduledoc """
  One edition of a play: its metadata. The text lives in `Playcode.PlayContent`.

  `code` (`EMOTHE0805_ISuppositi1551`, `AL0514_ElAusenteEnElLugar`) is how people, files and
  URLs name a play, unique across archived plays too. Postgres writes it from `library`
  (EMOTHE, AL for ARTELOPE, TEST for an admin's trial), `number` (FileMaker's title id for
  EMOTHE; one play per number in a library) and `slug`; a code given whole is taken apart
  (`split_code/1`).

  Plays form families. An original has a nil `relationship_type`. A translation,
  adaptation or later version (`relationship_types/0`) points at it through
  `parent_play_id`. A TEI file names the original by its `short_code/1`; while no
  play has that code, `pending_original_code` holds it, and
  `Catalogue.link_waiting_translations/0` links the two when the original arrives.

  `language` is the language the play is written in, from `<langUsage>` or the FileMaker
  index. It is not the TEI root's `xml:lang`, which is always "es".

  Who writes which column:

    * The TEI importer owns most of them. A re-import overwrites them in place.
    * The curators own the columns in `TeiImport`'s `@platform_owned`, which a
      re-import never touches.
    * `verse_count` and `auto_form` are derived from the text by
      `Catalogue.update_form_and_verse_count/1`; both are nil for a play without a text.
      Read the play's form through `form/1`, and whether it has a text through `has_text?/1`.
    * `deleted_at`, `content_version` and `content_changed_at` are written only by the
      functions and the triggers named next to them.

  `is_complete` decides what the static site publishes. `show_variants` decides whether
  readers see the play's textual variants; like `is_complete` it is Playcode's, never written
  to or read from the TEI file. So is `team_note`, a text only staff read (question 58),
  printed nowhere.

  The numbering rule says how the play's numbers are counted: `numbering_type` what is
  numbered (`V` each verse; `VP` verses and prose paragraphs; `VL` verses and printed prose
  lines; `S` each speech), `numbering_restart` where the count starts again (`never`, at each
  `act`, at each `scene`), and `numbering_manual`, numbers typed by hand and never recounted.
  It is written to the TEI header's `refsDecl`. `number_label/2` is how a number is cited.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Playcode.Catalogue.Revision
  alias Playcode.Text

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "plays" do
    field :title, :string
    field :title_sort, :string
    field :library, :string
    field :number, :integer
    field :slug, :string
    field :code, :string, writable: :never, read_after_writes: true
    field :language, :string, default: "es"
    field :author_name, :string
    field :author_sort, :string
    field :author_attribution, :string
    field :publication_date, :string
    field :verse_count, :integer
    field :auto_form, :string
    field :form, :string
    field :numbering_type, :string, default: "V"
    field :numbering_restart, :string, default: "never"
    field :numbering_manual, :boolean, default: false
    field :publisher, :string
    field :pub_place, :string
    field :availability_note, :string
    field :project_description, :string
    field :editorial_declaration, :string
    field :original_title, :string
    field :licence_url, :string
    field :licence_text, :string
    field :sponsor, :string
    field :funder, :string
    field :authority, :string
    field :parent_play_id, :binary_id
    field :relationship_type, :string
    field :pending_original_code, :string
    field :edition_title, :string
    field :is_complete, :boolean, default: false
    field :show_variants, :boolean, default: true
    field :team_note, :string
    field :historical_time, :string
    field :historical_time_note, :string
    field :composition_date_from, :integer
    field :composition_date_to, :integer
    field :composition_date_note, :string
    field :edition_notes, {:array, :string}, default: []
    embeds_many :revisions, Revision, on_replace: :delete

    # Set only through Catalogue.delete_play/1 and restore_play/1 — deliberately absent
    # from every cast list so no form can archive a play.
    field :deleted_at, :utc_datetime

    # Moved by Postgres whenever something this play's static pages show changes
    # (migration 20261005120000_track_play_content_version). Never written from here.
    field :content_version, :integer, writable: :never, read_after_writes: true
    # When content_version last moved: the date an EPUB of the play gives.
    field :content_changed_at, :utc_datetime, writable: :never, read_after_writes: true

    belongs_to :parent_play, Playcode.Catalogue.Play, define_field: false
    has_many :derived_plays, Playcode.Catalogue.Play, foreign_key: :parent_play_id

    has_many :editors, Playcode.Catalogue.PlayEditor
    has_many :sources, Playcode.Catalogue.PlaySource
    has_many :paratexts, Playcode.Catalogue.Paratext
    has_many :characters, Playcode.PlayContent.Character
    has_many :divisions, Playcode.PlayContent.Division
    has_many :elements, Playcode.PlayContent.Element
    has_many :play_places, Playcode.Places.PlayPlace
    has_many :witnesses, Playcode.Witnesses.Witness
    has_many :performances, Playcode.Performances.Performance
    has_one :statistic, Playcode.Statistics.PlayStatistic

    timestamps(type: :utc_datetime)
  end

  @valid_languages ~w(es en it ca fr pt)

  def valid_languages, do: @valid_languages

  @doc """
  What a play code may be: it names the play's files and its folder on the static site. It
  is what `clean_code/1` leaves, so a code always survives its own TEI file's import.
  """
  def code_format, do: ~r/\A[A-Za-z0-9_]+\z/

  @libraries ~w(EMOTHE AL TEST)
  @slug_format ~r/\A[A-Za-z0-9]+\z/
  @code_parts ~r/\A(EMOTHE|AL|TEST)(\d+)(?:_([A-Za-z0-9]+))?\z/

  @doc "A TEI file's or FileMaker's file name as a code: `EMOTHE0110_Hamlet(1603)` is `EMOTHE0110_Hamlet1603`."
  def clean_code(name), do: name |> String.trim() |> String.replace(~r/[^A-Za-z0-9_]/, "")

  @language_names %{
    "es" => "Español",
    "en" => "English",
    "it" => "Italiano",
    "ca" => "Català",
    "fr" => "Français",
    "pt" => "Português",
    "de" => "Deutsch"
  }

  def language_name(code), do: Map.get(@language_names, code, code)

  # FileMaker bus_tiemHistorico codes, recovered by pairing the code against the rendered
  # label across all 439 rows of the export. Codes 3 and 4 do not occur.
  #   1 tiempo_indeterminado   2 antiguo_testamento   5 edad_media
  #   6 siglo_xv               7 siglo_xvi            8 siglo_xvii
  #   9 tiempo_maravilloso    10 antiguedad_clasica  11 tiempo_alegorico
  @historical_times ~w(
    tiempo_indeterminado antiguo_testamento edad_media siglo_xv siglo_xvi
    siglo_xvii tiempo_maravilloso antiguedad_clasica tiempo_alegorico
  )

  def historical_times, do: @historical_times

  @forms ~w(verse occasional_verse prose mixed)
  @numbering_types ~w(V VP VL S)
  @numbering_restarts ~w(never act scene)

  @doc "What a numbering rule numbers: `numbering_type`'s values."
  def numbering_types, do: @numbering_types

  @doc "Where a numbering rule's count starts again: `numbering_restart`'s values."
  def numbering_restarts, do: @numbering_restarts

  @doc """
  The word a number is cited with, by the play's numbering type: a verse's (`:verse`), a prose
  paragraph's or printed line's (`:prose`), a range of verse numbers (`:range`). Placeholders
  until the researcher picks the words.
  """
  def number_label(%{numbering_type: "S"}, _kind), do: "int."
  def number_label(_play, :prose), do: "l."
  def number_label(_play, :range), do: "vv."
  def number_label(_play, :verse), do: "v."

  def forms, do: @forms

  @doc """
  The play's form as every page names it: the curator's choice when set, else the one
  worked out from the text (`auto_form/2`), which every import and content edit
  recomputes.
  """
  def form(%__MODULE__{form: form}) when is_binary(form), do: form
  def form(%__MODULE__{auto_form: auto_form}), do: auto_form

  @doc """
  What the play's text is counted in, by its `form/1`, the main measure first: speeches in
  prose, verses in verse, both where there is some of each.
  """
  def measures(play) do
    case form(play) do
      "prose" -> [:speeches]
      "occasional_verse" -> [:speeches, :verses]
      "mixed" -> [:verses, :speeches]
      _verse_or_none -> [:verses]
    end
  end

  @doc """
  Whether the play has a text: at least one verse line or line of prose, as the last
  import or content edit found.
  """
  def has_text?(%__MODULE__{auto_form: auto_form}), do: not is_nil(auto_form)

  # Question 23 still asks where verse and prose ends; nine tenths is Playcode's proposal,
  # applied until the project answers.
  @occasional_share 0.1
  @verse_share 0.9

  @doc """
  The form a text's verse and prose give, by the length of each (question 23): no verse
  is prose, under a tenth of the text in verse prose with occasional verse, from a tenth
  to under nine tenths verse and prose, more verse.
  """
  def auto_form(0, _prose_length), do: "prose"

  def auto_form(verse_length, prose_length) do
    share = verse_length / (verse_length + prose_length)

    cond do
      share < @occasional_share -> "occasional_verse"
      share < @verse_share -> "mixed"
      true -> "verse"
    end
  end

  @file_labels %{
    "verse" => "verso",
    "occasional_verse" => "prosaverso",
    "prose" => "prosa",
    "mixed" => "versoprosa"
  }

  @doc "A form as the EMOTHE files label it on `extent/@ana` (question 22): `verso`…"
  def file_label(form), do: Map.fetch!(@file_labels, form)

  @doc "The form a file's `extent/@ana` names, or nil for any other word."
  def form_of_file_label(label),
    do: Enum.find_value(@file_labels, fn {form, word} -> if word == label, do: form end)

  @doc """
  The part of a code before its first `_`: `EMOTHE0530` of
  `EMOTHE0530_LesAmoursTragiquesDePyrameEtThisbe`. It is what names a play for FileMaker
  and across versions of its file, whose readable tail may change, so a TEI file names a
  play's original by it.
  """
  def short_code(nil), do: nil
  def short_code(code), do: code |> String.split("_", parts: 2) |> hd()

  @doc "The composition years as printed: `1614`, `1600–1601`, or nil with none."
  def composition_years(%{composition_date_from: nil}), do: nil

  def composition_years(%{composition_date_from: from, composition_date_to: to})
      when to in [nil, from],
      do: "#{from}"

  def composition_years(%{composition_date_from: from, composition_date_to: to}),
    do: "#{from}–#{to}"

  # The bounds on each composition year, deliberately wide — the corpus is 16th–17th
  # century, but the column is a year and a curator fixing a typo should not fight the
  # validator. Public so the TEI importer can reject an out-of-range attribute before
  # it reaches the changeset, where the failure would roll back the whole play.
  @composition_year_range 1000..2100

  def composition_year_range, do: @composition_year_range

  @relationship_types ~w(traduccion adaptacion version)

  @doc """
  The kinds of play made from another, as a TEI file's main title names them
  (`<title type="adaptacion">`): the values of `relationship_type`. A `version` is a later
  version of a play (question 40). A refundición is an adaptation (question 15).
  """
  def relationship_types, do: @relationship_types

  def changeset(play, attrs) do
    play
    |> cast(attrs, [
      :title,
      :title_sort,
      :library,
      :number,
      :slug,
      :language,
      :author_name,
      :author_sort,
      :author_attribution,
      :publication_date,
      :verse_count,
      :auto_form,
      :form,
      :numbering_type,
      :numbering_restart,
      :numbering_manual,
      :publisher,
      :pub_place,
      :availability_note,
      :project_description,
      :editorial_declaration,
      :original_title,
      :licence_url,
      :licence_text,
      :sponsor,
      :funder,
      :authority,
      :parent_play_id,
      :relationship_type,
      :edition_title,
      :is_complete,
      :show_variants,
      :team_note,
      :historical_time,
      :historical_time_note,
      :composition_date_from,
      :composition_date_to,
      :composition_date_note,
      :edition_notes
    ])
    |> update_change(:edition_notes, &squeeze_notes/1)
    |> cast_embed(:revisions, sort_param: :revisions_order, drop_param: :revisions_delete)
    |> cast_code(attrs)
    |> validate_required([:title, :library, :number])
    |> validate_inclusion(:library, @libraries)
    |> validate_number(:number, greater_than: 0)
    |> validate_format(:slug, @slug_format)
    |> put_code()
    |> validate_code_kept_while_complete()
    |> validate_test_never_complete()
    |> validate_inclusion(:language, @valid_languages)
    |> validate_number(:verse_count, greater_than_or_equal_to: 0)
    |> validate_inclusion(:relationship_type, @relationship_types)
    |> validate_inclusion(:form, @forms)
    |> validate_inclusion(:numbering_type, @numbering_types)
    |> validate_inclusion(:numbering_restart, @numbering_restarts)
    |> validate_inclusion(:historical_time, @historical_times)
    |> validate_number(:composition_date_from,
      greater_than_or_equal_to: @composition_year_range.first,
      less_than_or_equal_to: @composition_year_range.last
    )
    |> validate_number(:composition_date_to,
      greater_than_or_equal_to: @composition_year_range.first,
      less_than_or_equal_to: @composition_year_range.last
    )
    |> validate_composition_date_span()
    |> unique_constraint(:code, name: :plays_library_number_index)
    |> unique_constraint(:code)
  end

  defp cast_code(changeset, attrs) do
    case Enum.find(attrs, fn {key, _} -> key in ["code", :code] end) do
      {_key, code} -> put_code_parts(changeset, code)
      nil -> changeset
    end
  end

  defp put_code_parts(changeset, code) do
    case split_code(code) do
      {:ok, parts} -> change(changeset, parts)
      :error -> add_error(changeset, :code, "has invalid format")
    end
  end

  # What Postgres will write, so a form shows the code before it is saved.
  defp put_code(changeset) do
    case {get_field(changeset, :library), get_field(changeset, :number)} do
      {library, number} when is_binary(library) and is_integer(number) ->
        put_change(changeset, :code, compose_code(library, number, get_field(changeset, :slug)))

      _incomplete ->
        changeset
    end
  end

  defp validate_test_never_complete(changeset) do
    if get_field(changeset, :library) == "TEST" and get_field(changeset, :is_complete),
      do: add_error(changeset, :is_complete, "a TEST play is never published"),
      else: changeset
  end

  @doc "A code as Postgres writes it: the number padded to four digits, never cut."
  def compose_code(library, number, slug) do
    code = library <> pad_number(number)
    if slug, do: code <> "_" <> slug, else: code
  end

  @doc "The play's number as its code and its file's `<idno>` give it: `0438`, `12345`."
  def padded_number(%{number: number}), do: pad_number(number)

  defp pad_number(number), do: number |> Integer.to_string() |> String.pad_leading(4, "0")

  @doc "A code's library, number and name, or `:error` for a code that is none of those."
  def split_code(code) when is_binary(code) do
    case Regex.run(@code_parts, code, capture: :all_but_first) do
      [library, number, slug] ->
        {:ok, %{library: library, number: String.to_integer(number), slug: slug}}

      [library, number] ->
        {:ok, %{library: library, number: String.to_integer(number), slug: nil}}

      nil ->
        :error
    end
  end

  def split_code(_code), do: :error

  @doc """
  The name a title gives a code, as the team writes them: accents and apostrophes dropped,
  each word capitalised. `I Suppositi, 1551` is `ISuppositi1551`.
  """
  def slug_from_title(title) when is_binary(title) do
    title
    |> String.normalize(:nfd)
    |> String.replace(~r/[^\x00-\x7F]|['’]/u, "")
    |> String.split(~r/[^A-Za-z0-9]+/, trim: true)
    |> Enum.map_join(&String.capitalize/1)
    |> case do
      "" -> nil
      slug -> slug
    end
  end

  def slug_from_title(_title), do: nil

  @doc "The libraries a code may start with: EMOTHE (once CTCE), ARTELOPE's AL, and TEST."
  def libraries, do: @libraries

  # A note left blank, in the file or the form, is no note.
  defp squeeze_notes(notes), do: notes |> Enum.map(&Text.squeeze/1) |> Enum.reject(&is_nil/1)

  # The static site files a play's pages under its code, so a complete play renamed would
  # leave the site at the next Generate. A draft's code is free.
  defp validate_code_kept_while_complete(changeset) do
    if changeset.data.is_complete and get_field(changeset, :is_complete) and
         Enum.any?([:library, :number, :slug], &Map.has_key?(changeset.changes, &1)),
       do: add_error(changeset, :code, "cannot be changed while the play is complete"),
       else: changeset
  end

  # Both endpoints or neither: a lone year is a half-filled form, not a dating.
  defp validate_composition_date_span(changeset) do
    from = get_field(changeset, :composition_date_from)
    to = get_field(changeset, :composition_date_to)

    cond do
      is_nil(from) and is_nil(to) ->
        changeset

      is_nil(to) ->
        add_error(changeset, :composition_date_from, "must be given together with the end year")

      is_nil(from) ->
        add_error(changeset, :composition_date_to, "must be given together with the start year")

      from > to ->
        add_error(changeset, :composition_date_to, "must not be before the start year")

      true ->
        changeset
    end
  end

  @doc """
  Changeset for manual form entry.
  """
  def form_changeset(play, attrs) do
    changeset(play, attrs)
  end
end
