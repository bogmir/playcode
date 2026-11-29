defmodule Playcode.PlayContent.Division do
  @moduledoc """
  A section of a play's text: an act holding scenes (`parent_id`), or a front-matter
  section such as the prologue, the dedication or the cast list (`elenco`).

  `type` is the TEI `@type` as the edition spells it: Spanish (`acto`, `jornada`,
  `escena`), English (`act`, `scene`) or French (`acte`). `PlaycodeWeb.PlayLabels` names
  it for display. `title` is the `<head>`. `position` orders a division among its siblings.
  A cast list also holds what its file says beside it: `intro`, the line before the list
  ("Hablan en ella las personas siguientes:"), and `note`, the note after it, each in
  paragraphs parted by a blank line.

  `loaded_elements` is filled when the play's content is loaded as a tree, never
  stored.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Playcode.PlayContent.Element

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "play_divisions" do
    field :type, :string
    field :number, :integer
    field :title, :string
    field :position, :integer, default: 0
    field :intro, :string
    field :note, :string

    belongs_to :play, Playcode.Catalogue.Play
    belongs_to :parent, __MODULE__
    has_many :children, __MODULE__, foreign_key: :parent_id
    has_many :elements, Playcode.PlayContent.Element
    has_many :notes, Playcode.PlayContent.Note, preload_order: [asc: :offset, asc: :position]

    has_many :entries, Playcode.PlayContent.CastListEntry,
      foreign_key: :cast_list_id,
      preload_order: [asc: :position, asc: :id]

    field :loaded_elements, {:array, :map}, virtual: true, default: []

    timestamps(type: :utc_datetime)
  end

  @doc """
  Keys pairing each of `siblings` with its counterpart in another edition, for the
  side-by-side comparison: its kind and its place among the siblings of that kind
  (`act-0`, `act-1`, `scene-0`). Editions spell and number divisions differently
  (`acto` against `act`, a scene with `n="1"` against one with none, a prologue numbered
  like the first act), so `type` and `number` do not pair them.
  """
  def sync_keys(siblings) do
    {keys, _seen} =
      Enum.map_reduce(siblings, %{}, fn division, seen ->
        kind = sync_kind(division.type)
        place = Map.get(seen, kind, 0)
        {"#{kind}-#{place}", Map.put(seen, kind, place + 1)}
      end)

    keys
  end

  @headed_as_act ~w(acto act acte jornada play)

  @doc """
  True when every output heads `division` as an act: an act, or the whole text of a play
  not parted into acts (`play`, 21 plays). The statistics count acts with their own list,
  which leaves `play` out: such a text has no acts to count.
  """
  def headed_as_act?(%{type: type}), do: type in @headed_as_act

  @doc "The kind `sync_keys/1` pairs a division of `type` by."
  def sync_kind(type) when type in @headed_as_act, do: "act"
  def sync_kind(type) when type in ~w(escena scene), do: "scene"
  def sync_kind(type) when type in ~w(prologo prologue), do: "prologue"
  def sync_kind(type), do: type

  @body_types ~w(acto jornada prologo argumento act acte play prologue induction epilogue
                 interlude dumb_show auto poem prose)

  @doc """
  The types of a division of the text itself, as the files write them between the acts:
  acts, and the prologues, inductions, interludes and dumb shows around them; and the
  whole text of a work that is not a play (question 41): the *Arte nuevo* and its verse
  translations, a `poem`, and its French translation, in `prose`: English words, as the
  project asked.
  """
  def body_types, do: @body_types

  @doc "The types of a whole text that is not a play, written as a plain `div`, not a `div1`."
  def whole_text_types, do: ~w(poem prose)

  @doc """
  A division's scenes, its children but its cast lists, each with its number from 1: a cast
  list between two scenes shares their positions, not their numbering.
  """
  def numbered_scenes(division),
    do: division.children |> Enum.reject(&(&1.type == "elenco")) |> Enum.with_index(1)

  @doc """
  An act's `children` as its file writes them: the cast lists that open the act, which
  stand before its own elements (a bare `<castList>`), and the rest, after them. An empty
  list is written as a division of its own, so it never opens an act.
  """
  def split_opening_lists(children),
    do: Enum.split_while(children, &(&1.type == "elenco" and &1.entries != []))

  @doc """
  A division's parts in the order its file writes them, which every page prints: the cast
  lists that open it (`split_opening_lists/1`), its own elements, its other children, then
  its closing formulas (`Element.split_trailers/1`).
  """
  def parts(division) do
    {opening, children} = division |> Map.get(:children, []) |> split_opening_lists()
    {elements, trailers} = division |> Map.get(:loaded_elements, []) |> Element.split_trailers()
    %{opening: opening, elements: elements, children: children, trailers: trailers}
  end

  def changeset(division, attrs) do
    division
    |> cast(attrs, [:type, :number, :title, :position, :intro, :note, :play_id, :parent_id])
    |> beside_list_only()
    |> validate_required([:type])
    |> validate_inclusion(:type, ~w(
      acto escena prologo argumento dedicatoria elenco front jornada introduccion_editor
      act scene prologue epilogue induction
      acte scene prologue epilogue
      play circunstancia_accion introduccion_editor_digital nota_edicion_digital head_title
      interlude dumb_show auto poem prose
    ))
  end

  # Only a cast list holds what its file says beside it: a division retyped from one drops
  # them, as its file would.
  defp beside_list_only(changeset) do
    if get_field(changeset, :type) == "elenco",
      do: changeset,
      else: change(changeset, intro: nil, note: nil)
  end
end
