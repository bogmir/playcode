defmodule Playcode.Import.Piece do
  @moduledoc """
  A piece of a text from Word: what the review shows as one row and gives one kind.

  `id` is its place in the list, `line` the paragraph it came from, the proposed kind and
  aside tell a correction from a confirmation, and `source` says what gave its kind:
  `:rules`, a `:tag`, or the rules for text typed with no tag in a premarked file
  (`:untagged`). What comes before the first heading is front matter, written as typed and
  never a doubt. `stanza` is the `{M}` before a verse: the verse opens a stanza, of
  `stanza_type` (`Stanzas.types/0`) or of none yet.

  Each kind has its premarking tag and the segment `WordParser.segments/1` reads it as.
  """

  @enforce_keys ~w(id line text kind aside stanza stanza_type sure reasons reviewed
                   front_matter proposed_kind proposed_aside source)a
  defstruct @enforce_keys

  @kinds [
    speaker: {"P", :speaker},
    v: {"V", :verse},
    vi: {"TI", :verse_initial},
    vm: {"TM", :verse_middle},
    vf: {"TF", :verse_final},
    pr: {"PR", :prose},
    stage: {"AC", :stage_direction},
    mark: {"AP", :aside},
    scene: {"E", :scene},
    act: {"A", :act}
  ]
  @of_segment Map.new(@kinds, fn {kind, {_tag, segment}} -> {segment, kind} end)

  @doc "The kinds a piece can be given, in the order the page offers them."
  def kinds, do: Keyword.keys(@kinds)

  def tag(kind), do: @kinds |> Keyword.fetch!(kind) |> elem(0)

  @doc "The kind of a piece read from a `WordParser.segments/1` segment."
  def of_segment(segment), do: Map.fetch!(@of_segment, segment)

  defguard is_spoken(kind) when kind in ~w(v vi vm vf pr)a
  defguard is_verse(kind) when kind in ~w(v vi vm vf)a
  defguard is_heading(kind) when kind in ~w(act scene)a
  defguard is_stage(kind) when kind in ~w(stage mark)a

  @doc """
  Whether the piece is a verse that opens a stanza; a piece of another kind keeps the mark
  unused.
  """
  def opens_stanza?(piece), do: piece.stanza and is_verse(piece.kind)

  def doubt?(piece), do: not (piece.sure or piece.reviewed or piece.front_matter)
end
