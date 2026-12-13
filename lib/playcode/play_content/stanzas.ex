defmodule Playcode.PlayContent.Stanzas do
  @moduledoc """
  A stanza's type, `play_elements.verse_type` on its line group, and FileMaker's way of
  giving it: one type given down a run of stanzas (`fill_down/2`), as a researcher types
  70 redondillas in a row once. `free` is a type: the files' line groups that hold a
  speech's verses, which no fill may turn into stanzas.
  """

  @names [
    {"redondilla", "Redondilla"},
    {"romance", "Romance"},
    {"romance_tirada", "Romance tirada"},
    {"octava_real", "Octava real"},
    {"soneto", "Soneto"},
    {"decima", "Decima"},
    {"terceto", "Terceto"},
    {"silva", "Silva"},
    {"quintilla", "Quintilla"},
    {"lira", "Lira"},
    {"cancion", "Cancion"},
    {"free", "Free"},
    {"otro", "Otro"}
  ]

  @doc "The types a stanza is given, in the order the pages offer them."
  def types, do: Enum.map(@names, &elem(&1, 0))

  @doc "The types as a select's options, each named as the editors know it."
  def options, do: Enum.map(@names, fn {type, name} -> {name, type} end)

  @doc """
  A stanza's select: the blank option, the types, and `current` as stored when the list does
  not hold it, as the corpus's pareado or nona.
  """
  def options(current) do
    own = if untyped?(current) or current in types(), do: [], else: [{current, current}]
    [{"", ""} | options()] ++ own
  end

  @doc "A type's name; one no list holds, as stored."
  def name(type), do: List.keyfind(@names, type, 0, {type, type}) |> elem(1)

  def untyped?(type), do: type in [nil, "", "nil"]

  @doc """
  `types`, one per stanza in reading order, with the type at `from` given to each stanza
  after it that has none, up to the first that has one.
  """
  def fill_down(types, from) do
    {before, [type | rest]} = Enum.split(types, from)
    {run, after_run} = Enum.split_while(rest, &untyped?/1)
    before ++ List.duplicate(type, length(run) + 1) ++ after_run
  end
end
