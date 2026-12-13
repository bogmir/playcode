defmodule Playcode.Import.PieceDraft do
  @moduledoc """
  The play a review's pieces would make (`WordParser.draft/2` over
  `TextFromWord.premarked_lines/1`), told back on the pieces: the import's warnings and errors
  on the piece each is about, each verse's number and split-verse lead, and the headings the
  import reads as their act's closing words.

  The draft speaks of lines; a line's pieces share them by kind. A verse line or prose
  element takes the line's spoken pieces in order, so prose the import joins onto the line
  above, and a verse a stage direction splits, leave the later piece without a number.
  """

  alias Playcode.Import.{Piece, TextFromWord, WordParser}
  require Piece
  alias Playcode.PlayContent.{Element, SplitVerses}

  @empty %{
    draft: nil,
    warnings: %{},
    errors: %{},
    numbers: %{},
    leads: %{},
    closings: MapSet.new()
  }

  def build(pieces, play) do
    lines = TextFromWord.premarked_lines(pieces)
    text = Enum.map_join(lines, "\n", &elem(&1, 0))

    if String.trim(text) == "" do
      @empty
    else
      {:ok, draft} = WordParser.draft(WordParser.paragraphs_from_text(text), play)
      by_id = Map.new(pieces, &{&1.id, &1})

      on_line =
        lines |> Enum.map(fn {_text, ids} -> Enum.map(ids, &by_id[&1]) end) |> List.to_tuple()

      spoken = spoken_pieces(draft, on_line)
      verses = Element.verse_lines(draft.divisions)

      %{
        draft: draft,
        warnings: on_pieces(draft.warnings, on_line),
        errors: on_pieces(draft.errors, on_line),
        numbers:
          for(
            element <- all_elements(draft.divisions),
            element.line_number,
            piece_id = spoken[element.id],
            into: %{},
            do: {piece_id, element.line_number}
          ),
        leads:
          for(
            {element_id, lead} <- SplitVerses.leads(verses),
            piece_id = spoken[element_id],
            into: %{},
            do: {piece_id, lead}
          ),
        closings: act_closing_headings(draft, on_line)
      }
    end
  end

  def open_warning?(%{warnings: warnings}, piece),
    do: Map.has_key?(warnings, piece.id) and not piece.reviewed

  @doc "A piece to correct before or after the import: an open warning, or an error."
  def to_correct?(review, piece),
    do: open_warning?(review, piece) or Map.has_key?(review.errors, piece.id)

  @doc "A piece the page leads the researcher to: a doubt, or one to correct."
  def to_look_at?(review, piece), do: Piece.doubt?(piece) or to_correct?(review, piece)

  @doc "What the review says of one piece, as the page's row takes it."
  def on_piece(review, piece) do
    %{
      warning: open_warning?(review, piece),
      warnings: Map.get(review.warnings, piece.id, []),
      errors: Map.get(review.errors, piece.id, []),
      number: review.numbers[piece.id],
      lead: review.leads[piece.id],
      closes_act: piece.id in review.closings
    }
  end

  @doc """
  For a middle or final part with no initial part before it, the verse before it that could
  be one; nil when the spoken piece before it is not a whole verse.
  """
  def initial_for(review, pieces, piece) do
    if :part_without_initial in Map.get(review.warnings, piece.id, []) do
      pieces
      |> Enum.take(piece.id)
      |> Enum.reverse()
      |> Enum.find(&Piece.is_spoken(&1.kind))
      |> case do
        %{kind: :v} = verse -> verse
        _other -> nil
      end
    end
  end

  defp on_pieces(notices, on_line) do
    notices
    |> Enum.map(fn %{line: line, kind: kind} -> {about(kind, elem(on_line, line)), kind} end)
    |> Enum.reject(&match?({nil, _kind}, &1))
    |> Enum.group_by(&elem(&1, 0).id, &elem(&1, 1))
  end

  defp about(kind, pieces) do
    Enum.find(pieces, &about?(kind, &1)) || List.first(pieces)
  end

  defp about?(kind, piece) when kind in [:untagged, :unknown_tag, :dropped_text],
    do: piece.source == :untagged

  defp about?(:part_without_initial, piece), do: piece.kind in [:vm, :vf]
  defp about?(:initial_unfinished, piece), do: piece.kind == :vi
  defp about?(:empty_scene, piece), do: piece.kind == :scene
  defp about?(_kind, piece), do: Piece.is_spoken(piece.kind)

  defp spoken_pieces(draft, on_line) do
    draft.divisions
    |> all_elements()
    |> Enum.filter(&(&1.type in ~w(verse_line prose)))
    |> Enum.group_by(&Map.fetch!(draft.lines, &1.id))
    |> Enum.flat_map(fn {line, elements} ->
      pieces = on_line |> elem(line) |> Enum.filter(&Piece.is_spoken(&1.kind))
      Enum.zip_with(elements, pieces, &{&1.id, &2.id})
    end)
    |> Map.new()
  end

  defp act_closing_headings(draft, on_line) do
    for element <- all_elements(draft.divisions),
        element.type == "trailer",
        piece <- elem(on_line, Map.fetch!(draft.lines, element.id)),
        Piece.is_heading(piece.kind),
        into: MapSet.new(),
        do: piece.id
  end

  defp all_elements(divisions) do
    for division <- divisions,
        division <- [division | division.children],
        element <- division.loaded_elements,
        element <- with_descendants(element),
        do: element
  end

  defp with_descendants(element),
    do: [element | Enum.flat_map(element.children, &with_descendants/1)]
end
