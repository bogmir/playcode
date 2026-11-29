defmodule Playcode.Import.OriginalRows do
  @moduledoc """
  The original's item beside each row of a translation under review, for the Original tab of
  Text from Word.

  Headings anchor the scenes: a scene pairs with the original's of the same kind and place, as
  `Division.sync_keys/1` pairs a comparison's. Within a scene, speakers, stage directions and
  speeches line up by kind (`List.myers_difference/2`), a run of spoken pieces standing for one
  speech; the items left between two that line up pair in order, and there the original's kind
  can differ from the piece's: `hint?`. Names are not matched, as they differ between
  languages.
  """

  alias Playcode.Import.UnmarkedText
  alias Playcode.PlayContent.{Division, InlineMarkup}

  @doc """
  `%{piece_id => %{kind, text, lines, hint?}}` for the pieces of a translation beside the
  `divisions` of its original (`PlayContent.load_play_content/2`); `kind` is `:speaker`,
  `:stage` or `:speech`, `lines` a speech's count of lines.
  """
  def align(pieces, divisions) do
    originals = original_scenes(divisions)

    for {key, items} <- translation_scenes(pieces),
        {item, original} <- pair(items, Map.get(originals, key, [])),
        into: %{},
        do: {item.id, Map.put(original, :hint?, original.kind != item.kind)}
  end

  defp translation_scenes(pieces) do
    {scenes, _counts} =
      pieces
      |> Enum.reject(& &1.front_matter)
      |> Enum.map_reduce({nil, nil, %{}}, fn piece, {key, act, seen} ->
        case piece.kind do
          :act ->
            kind = act_kind(piece.text)
            place = Map.get(seen, kind, 0)
            act = "#{kind}-#{place}"
            {{act, nil}, {act, act, seen |> Map.put(kind, place + 1) |> Map.put(:scene, 0)}}

          :scene ->
            place = Map.get(seen, :scene, 0)
            key = Enum.join(List.wrap(act) ++ ["scene-#{place}"], "/")
            {{key, nil}, {key, act, Map.put(seen, :scene, place + 1)}}

          kind ->
            {{key, class(kind) && %{id: piece.id, kind: class(kind), lines: 1}}, {key, act, seen}}
        end
      end)

    scenes
    |> Enum.chunk_by(&elem(&1, 0))
    |> Map.new(fn [{key, _} | _] = scene ->
      {key, scene |> Enum.map(&elem(&1, 1)) |> Enum.reject(&is_nil/1) |> speeches()}
    end)
  end

  defp act_kind(text) do
    cond do
      text =~ ~r/pr[oó]log/iu -> "prologue"
      text =~ ~r/[eé]p[ií]log/iu -> "epilogue"
      true -> "act"
    end
  end

  defp class(:speaker), do: :speaker
  defp class(kind) when kind in [:stage, :mark], do: :stage

  defp class(kind) do
    if UnmarkedText.spoken?(kind), do: :speech
  end

  defp original_scenes(divisions) do
    for {division, key} <- Enum.zip(divisions, Division.sync_keys(divisions)),
        {scene, key} <- [
          {division, key}
          | Enum.zip(
              division.children,
              Enum.map(Division.sync_keys(division.children), &"#{key}/#{&1}")
            )
        ],
        into: %{},
        do: {key, scene.loaded_elements |> Enum.flat_map(&items/1) |> speeches()}
  end

  defp items(%{type: "speech"} = speech) do
    speaker = if speech.speaker_label, do: [item(:speaker, speech.speaker_label)], else: []
    speaker ++ Enum.flat_map(speech.children, &items/1)
  end

  defp items(%{type: "line_group"} = group), do: Enum.flat_map(group.children, &items/1)

  defp items(%{type: type} = line) when type in ~w(verse_line prose),
    do: [item(:speech, line.content)]

  defp items(%{type: "stage_direction"} = stage), do: [item(:stage, stage.content)]
  defp items(_element), do: []

  defp item(kind, text), do: %{kind: kind, text: InlineMarkup.plain(text || ""), lines: 1}

  defp speeches(items) do
    items
    |> Enum.reduce([], fn
      %{kind: :speech}, [%{kind: :speech} = speech | items] ->
        [%{speech | lines: speech.lines + 1} | items]

      item, items ->
        [item | items]
    end)
    |> Enum.reverse()
  end

  defp pair(items, originals) do
    script = List.myers_difference(Enum.map(items, & &1.kind), Enum.map(originals, & &1.kind))

    {pairs, _items, _originals, {left, right}} =
      Enum.reduce(script, {[], items, originals, {[], []}}, fn
        {:eq, same}, {pairs, items, originals, {left, right}} ->
          {mine, items} = Enum.split(items, length(same))
          {theirs, originals} = Enum.split(originals, length(same))
          {Enum.zip(mine, theirs) ++ Enum.zip(left, right) ++ pairs, items, originals, {[], []}}

        {:del, gone}, {pairs, items, originals, {left, right}} ->
          {mine, items} = Enum.split(items, length(gone))
          {pairs, items, originals, {left ++ mine, right}}

        {:ins, added}, {pairs, items, originals, {left, right}} ->
          {theirs, originals} = Enum.split(originals, length(added))
          {pairs, items, originals, {left, right ++ theirs}}
      end)

    Enum.zip(left, right) ++ pairs
  end
end
