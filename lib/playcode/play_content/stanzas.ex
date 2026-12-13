defmodule Playcode.PlayContent.Stanzas do
  @moduledoc """
  A stanza's type, `play_elements.verse_type` on its line group. `free` is a type: the
  files' line groups that hold a speech's verses.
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

  @doc "The types as a select's options, each named as the editors know it."
  def options, do: Enum.map(@names, fn {type, name} -> {name, type} end)
end
