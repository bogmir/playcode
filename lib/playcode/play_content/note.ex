defmodule Playcode.PlayContent.Note do
  @moduledoc """
  An editor's or translator's gloss on one word of the play text: a TEI `<note>` in the
  body. It hangs on an element (a verse line, a prose paragraph, a stage direction, a
  trailer, or a speech, whose note is on its speaker label) or on a division's heading,
  `offset` graphemes into that text's plain form (`InlineMarkup.plain/1`, so the `<<…>>`
  markers do not count). `position` orders the notes at one offset.

  `n` is the source's number, kept for the TEI export and never shown: readers see
  `number`, which `PlayContent.load_play_content/1` fills in reading order. `type` is
  TEI's (`types/0` lists the ones the admin offers); the importer keeps whatever the file
  says but for two slips (`TeiParser.note_type/1`).
  `body` is paragraphs separated by a blank line, italics as `<<…>>`.

  A variant (`variant?/1`) is an entry of the critical apparatus, a TEI `<app>`: `n` its
  `n`, `variant_type` its `type`, both as written, `range_end` the line its `to` reaches
  (nil when the file named none it has), `readings` its `<lem>` and `<rdg>`s
  (`Note.Reading`), `body` its own note or nil. Spec:
  docs/superpowers/specs/2026-10-16-critical-apparatus-design.md.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Playcode.PlayContent.{Division, Element, InlineMarkup}
  alias Playcode.PlayContent.Note.Reading

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  # The types the admin offers: who wrote the note. Not "variantes", three notes' in
  # EMOTHE0560: labelled "Textual variant" (PlayLabels), it would read like an entry of
  # the apparatus.
  @types ~w(traductor editor editor_critico editor_digital autor)

  # What a note is about, as 151 notes in five files type it: the kind of the <rs> around
  # the words since question 63, so not offered; those notes keep theirs until task A8.
  @subject_types ~w(latinismo toponimo_aludido toponimo_accion atrezzo oficio vestuario
                    espacio gesto_movimiento efectos_especiales)

  # The type of an entry of the critical apparatus. Not "variantes", an ordinary note's.
  @variant "variante"

  # A word a note can follow: letters and digits, an apostrophe inside.
  @word ~r/[\p{L}\p{N}'’]+/u

  schema "play_notes" do
    field :offset, :integer
    field :position, :integer, default: 0
    field :n, :string
    field :type, :string
    field :term, :string
    field :body, :string
    field :variant_type, :string
    field :number, :integer, virtual: true

    embeds_many :readings, Reading, on_replace: :delete

    belongs_to :play, Playcode.Catalogue.Play
    belongs_to :element, Playcode.PlayContent.Element
    belongs_to :range_end, Playcode.PlayContent.Element
    belongs_to :division, Playcode.PlayContent.Division

    timestamps(type: :utc_datetime)
  end

  @doc "The note types the admin offers, as TEI spells them."
  def types, do: @types

  @doc "The subjects a note or an `<rs>` can name (question 17's kinds)."
  def subject_types, do: @subject_types

  @doc "The `type` a variant is stored with: an entry of the critical apparatus, a TEI `<app>`."
  def variant, do: @variant

  @doc "True for a variant (`variant/0`), false for a note."
  def variant?(%{type: type}), do: type == @variant

  @doc """
  `note` with each reading's `sigla`: every siglum its `wit` names, with what `names`
  (`Witnesses.short_names/1`) says it names, or nil.
  """
  def name_witnesses(%__MODULE__{} = note, names) do
    readings =
      Enum.map(note.readings, fn reading ->
        %{reading | sigla: Enum.map(Reading.sigla(reading.wit), &{&1, names[&1]})}
      end)

    %{note | readings: readings}
  end

  @doc """
  A note's text, or a variant's readings, each its witnesses and text ("#H llama · #P3
  falta"), then its own note: what the admin's lists show of it.
  """
  def summary(%__MODULE__{} = note) do
    readings =
      Enum.map(note.readings, fn reading ->
        [reading.wit, reading.text] |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(" ")
      end)

    (readings ++ List.wrap(note.body)) |> Enum.reject(&(&1 == "")) |> Enum.join(" · ")
  end

  @doc "A note's paragraphs, or a text's, in order; none for no text (a variant with no note)."
  def paragraphs(%__MODULE__{body: body}), do: paragraphs(body)
  def paragraphs(nil), do: []

  def paragraphs(text) when is_binary(text) do
    text
    |> String.split(~r/\n\s*\n/)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  @doc """
  The notes in `divisions` (as `PlayContent.load_play_content/1` gives them) in reading
  order: a division's heading, its own text, then its scenes; an element's own notes (a
  speech's, on its speaker), then its children's. Note numbers follow this order.
  """
  def reading_order(divisions), do: divisions |> with_anchors() |> Enum.map(& &1.note)

  @doc """
  `reading_order/1` with where each note is: `%{note, anchor, division, scene}`, `anchor`
  the element or division it hangs on, `division` the top-level division of `divisions`
  and `scene` its child holding the note, or nil.
  """
  def with_anchors(divisions) when is_list(divisions),
    do: Enum.flat_map(divisions, &with_anchors/1)

  def with_anchors(%Division{} = division), do: division_notes(division, division, nil)

  defp division_notes(anchor, division, scene) do
    at = %{division: division, scene: scene}
    {opening, children} = anchor.children |> loaded() |> Division.split_opening_lists()
    {elements, trailers} = Element.split_trailers(anchor.loaded_elements)
    in_division = &division_notes(&1, division, &1)
    in_elements = &element_notes(&1, at)

    Enum.map(anchor.notes, &Map.merge(at, %{note: &1, anchor: anchor})) ++
      Enum.flat_map(opening, in_division) ++
      Enum.flat_map(elements, in_elements) ++
      Enum.flat_map(children, in_division) ++ Enum.flat_map(trailers, in_elements)
  end

  defp element_notes(%Element{} = element, at) do
    Enum.map(element.notes, &Map.merge(at, %{note: &1, anchor: element})) ++
      Enum.flat_map(loaded(element.children), &element_notes(&1, at))
  end

  defp loaded(%Ecto.Association.NotLoaded{}), do: []
  defp loaded(list), do: list

  @doc """
  The word a note glosses: its `term`, or else the last word of `text` (the text it hangs
  on, as `PlayContent.anchor_text/1` gives it) before its offset, or nil when there is none.
  """
  def glossed(%__MODULE__{term: term}, _text) when is_binary(term) and term != "", do: term

  def glossed(%__MODULE__{offset: offset}, text) do
    before = text |> InlineMarkup.plain() |> String.slice(0, offset)

    case Regex.scan(@word, before) do
      [] -> nil
      words -> words |> List.last() |> hd()
    end
  end

  @doc """
  Where a note can go in `text`: after each word, as `{word, offset}`, a repeated word
  numbered ("partes (2)"). The offset counts graphemes of the plain text.
  """
  def word_ends(text) do
    plain = InlineMarkup.plain(text)

    {ends, _seen} =
      @word
      |> Regex.scan(plain, return: :index)
      |> Enum.map_reduce(%{}, fn [{start, length}], seen ->
        word = binary_part(plain, start, length)
        count = Map.get(seen, word, 0) + 1
        label = if count == 1, do: word, else: "#{word} (#{count})"
        offset = String.length(binary_part(plain, 0, start + length))
        {{label, offset}, Map.put(seen, word, count)}
      end)

    ends
  end

  def changeset(note, attrs) do
    changeset =
      note
      |> cast(attrs, [
        :offset,
        :position,
        :n,
        :type,
        :term,
        :body,
        :variant_type,
        :range_end_id,
        :play_id,
        :element_id,
        :division_id
      ])
      |> cast_embed(:readings, sort_param: :readings_order, drop_param: :readings_delete)
      |> lemma_first()

    # A note is its text; a variant may have no note of its own.
    required =
      if variant?(%{type: get_field(changeset, :type)}),
        do: [:offset, :play_id],
        else: [:offset, :body, :play_id]

    changeset
    |> validate_required(required)
    |> validate_number(:offset, greater_than_or_equal_to: 0)
    |> check_constraint(:element_id, name: :one_anchor)
    |> foreign_key_constraint(:element_id)
    |> foreign_key_constraint(:division_id)
  end

  # TEI allows an <app> one <lem>, and first. The form's "Edition's reading" checkbox sits
  # on every row, so two are refused and the one there is goes first (a stable sort).
  defp lemma_first(changeset) do
    if Enum.count(get_field(changeset, :readings), & &1.lemma) > 1,
      do: add_error(changeset, :readings, "Only one reading can be the edition's"),
      else:
        update_change(
          changeset,
          :readings,
          &Enum.sort_by(&1, fn r -> not get_field(r, :lemma) end)
        )
  end
end
