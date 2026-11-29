defmodule Playcode.Import.MeasureCheck do
  @moduledoc """
  Doubts the verse the rules are sure of where its syllables do not hold the measure.

  The play's measure is the most common count of the whole verses the rules are sure of, the
  local measure the most common of the eight on either side of a piece. A whole verse more than
  two syllables off both is doubted, `{:off_measure, count, measure}`; a split verse whose parts
  joined are off the same way is doubted every part, `{:split_off_measure, count, measure}`,
  `measure` being the local one. It only ever takes `sure` away and gives a reason: no kind
  changes. A language `Syllables` cannot count, or a text with no sure whole verse, is not
  checked.

  `doubt_prose/2` is the reverse: prose typed a printed line to a paragraph goes on in lower
  case, so two sure prose pieces in a row that each open with a capital (after an opening quote
  or parenthesis) and each come within two syllables of the play's measure are doubted,
  `{:measure_in_prose, count, measure}`: a song or a couplet in a prose speech. A play with
  fewer sure whole verses than the local measure's window has no measure for it.
  """

  alias Playcode.Import.Syllables

  @tolerance 2
  @window 8

  def doubt(pieces, language) do
    case sure_counts(pieces, language) do
      [] -> pieces
      [nil | _] -> pieces
      sure -> doubt(pieces, language, List.to_tuple(sure))
    end
  end

  def doubt_prose(pieces, language) do
    case sure_counts(pieces, language) do
      [count | _] = sure when count != nil and length(sure) > 2 * @window ->
        doubt_prose(pieces, language, mode(sure))

      _too_few ->
        pieces
    end
  end

  defp doubt_prose(pieces, language, measure) do
    in_measure =
      Enum.map(pieces, fn piece ->
        count =
          piece.kind == :pr and piece.sure and opens_with_capital?(piece.text) and
            Syllables.count(piece.text, language)

        if count && abs(count - measure) <= @tolerance, do: {piece.id, count}
      end)

    doubts =
      in_measure
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.flat_map(fn
        [{_, _} = one, {_, _} = other] -> [one, other]
        _ -> []
      end)
      |> Map.new(fn {id, count} -> {id, {:measure_in_prose, count, measure}} end)

    with_reasons(pieces, doubts)
  end

  defp opens_with_capital?(text), do: Regex.match?(~r/^\s*["'“‘«(]*\p{Lu}/u, text)

  defp sure_counts(pieces, language),
    do: for(piece <- pieces, sure_verse?(piece), do: Syllables.count(piece.text, language))

  defp doubt(pieces, language, sure) do
    play = sure |> Tuple.to_list() |> mode()
    nearest = nearest_sure_verse(pieces)

    measure_off = fn count, piece ->
      local = local_measure(sure, nearest[piece.id])
      if abs(count - play) > @tolerance and abs(count - local) > @tolerance, do: local
    end

    doubts =
      pieces
      |> verses()
      |> Enum.flat_map(fn parts ->
        count = Syllables.count(Enum.map_join(parts, " ", & &1.text), language)

        case {measure_off.(count, hd(parts)), parts} do
          {nil, _parts} ->
            []

          {measure, [whole]} ->
            [{whole.id, {:off_measure, count, measure}}]

          {measure, parts} ->
            for part <- parts, do: {part.id, {:split_off_measure, count, measure}}
        end
      end)
      |> Map.new()

    with_reasons(pieces, doubts)
  end

  defp with_reasons(pieces, doubts) do
    Enum.map(pieces, fn piece ->
      case Map.fetch(doubts, piece.id) do
        {:ok, reason} -> %{piece | sure: false, reasons: piece.reasons ++ [reason]}
        :error -> piece
      end
    end)
  end

  defp sure_verse?(piece), do: piece.kind == :v and piece.sure

  defp nearest_sure_verse(pieces) do
    {nearest, _} =
      Enum.map_reduce(pieces, {0, 0}, fn piece, {last, seen} ->
        if sure_verse?(piece),
          do: {{piece.id, seen}, {seen, seen + 1}},
          else: {{piece.id, last}, {last, seen}}
      end)

    Map.new(nearest)
  end

  defp verses(pieces) do
    {verses, _run} =
      Enum.flat_map_reduce(pieces, [], fn piece, run ->
        case {piece.kind, run} do
          {:v, run} -> {[[piece]], run}
          {:vi, _run} -> {[], [piece]}
          {:vm, [_ | _]} -> {[], [piece | run]}
          {:vf, [_ | _]} -> {[Enum.reverse([piece | run])], []}
          _other -> {[], run}
        end
      end)

    verses
  end

  defp local_measure(sure, at) do
    for(n <- max(at - @window, 0)..min(at + @window, tuple_size(sure) - 1), do: elem(sure, n))
    |> mode()
  end

  defp mode(counts) do
    frequencies = Enum.frequencies(counts)
    most = frequencies |> Map.values() |> Enum.max()
    Enum.find(counts, &(frequencies[&1] == most))
  end
end
