defmodule Playcode.Import.KeptReview do
  @moduledoc """
  A review of a text from Word as the browser keeps it until it is imported: the paragraphs
  and the pieces reviewed (`corrections/1`). What the browser gives back is checked, every
  field, before the paragraphs are read again and each correction whose piece still has the
  same text is put back (`restore/4`). A review kept before 2026-12-12 has no stanza mark in
  its corrections: each piece keeps its own. A piece not reviewed is kept for the stanza type
  given down to it, and only that comes back.
  """

  alias Playcode.Import.{Piece, TextFromWord}
  alias Playcode.PlayContent.Stanzas

  @max_paragraphs 50_000
  @changes [:kind, :aside, :stanza, :stanza_type]

  @doc """
  What the browser keeps of a review besides the paragraphs: the pieces reviewed, and those
  given a stanza type.
  """
  def corrections(pieces) do
    for piece <- pieces,
        piece.reviewed or piece.stanza_type != nil,
        piece.kind in Piece.kinds() do
      %{
        id: piece.id,
        text: piece.text,
        kind: piece.kind,
        aside: piece.aside,
        stanza: piece.stanza,
        stanza_type: piece.stanza_type,
        reviewed: piece.reviewed
      }
    end
  end

  @doc """
  The paragraphs and corrections a browser kept, checked, as `{:ok, paragraphs, pieces}`;
  `:error` if anything in them is not what `WordLayout` and `corrections/1` give.
  """
  def restore(format, paragraphs, corrections, language) when format in [:premarked, :unmarked] do
    with {:ok, paragraphs} <- check_paragraphs(paragraphs),
         {:ok, corrections} <- check_corrections(corrections) do
      {:ok, paragraphs, read(format, paragraphs, corrections, language)}
    end
  end

  defp read(format, paragraphs, corrections, language) do
    Enum.reduce(corrections, TextFromWord.read(format, paragraphs, language), fn correction,
                                                                                 pieces ->
      case Enum.at(pieces, correction.id) do
        %{text: text} when text == correction.text ->
          put_back(pieces, correction)

        _ ->
          pieces
      end
    end)
  end

  defp put_back(pieces, %{reviewed: true} = correction),
    do: TextFromWord.review(pieces, correction.id, Map.to_list(Map.take(correction, @changes)))

  defp put_back(pieces, correction) do
    List.update_at(
      pieces,
      correction.id,
      &%{&1 | stanza_type: Map.get(correction, :stanza_type, &1.stanza_type)}
    )
  end

  defp check_paragraphs(list) when is_list(list) and length(list) <= @max_paragraphs do
    paragraphs = Enum.map(list, &paragraph/1)

    if Enum.all?(paragraphs) and text_bytes(paragraphs) <= TextFromWord.max_bytes(),
      do: {:ok, paragraphs},
      else: :error
  end

  defp check_paragraphs(_list), do: :error

  defp paragraph(%{
         "runs" => runs,
         "indent" => indent,
         "first_line" => first_line,
         "align" => align
       })
       when is_list(runs) and is_integer(indent) and is_integer(first_line) and
              (is_nil(align) or (is_binary(align) and byte_size(align) <= 20)) do
    runs = Enum.map(runs, &run/1)

    if Enum.all?(runs),
      do: %{runs: runs, indent: indent, first_line: first_line, align: align}
  end

  defp paragraph(_paragraph), do: nil

  defp run(%{"text" => text, "italic" => italic}) when is_binary(text) and is_boolean(italic),
    do: if(String.valid?(text), do: %{text: text, italic: italic})

  defp run(_run), do: nil

  defp text_bytes(paragraphs),
    do: paragraphs |> Enum.flat_map(& &1.runs) |> Enum.map(&byte_size(&1.text)) |> Enum.sum()

  defp check_corrections(list) when is_list(list) and length(list) <= @max_paragraphs * 10 do
    corrections = Enum.map(list, &correction/1)
    if Enum.all?(corrections), do: {:ok, corrections}, else: :error
  end

  defp check_corrections(_list), do: :error

  defp correction(
         %{
           "id" => id,
           "text" => text,
           "kind" => kind,
           "aside" => aside,
           "reviewed" => reviewed
         } = correction
       )
       when is_integer(id) and id >= 0 and is_binary(text) and is_boolean(aside) and
              is_boolean(reviewed) do
    case {Enum.find(Piece.kinds(), &(Atom.to_string(&1) == kind)), correction["stanza"]} do
      {nil, _stanza} ->
        nil

      {kind, nil} ->
        %{id: id, text: text, kind: kind, aside: aside, reviewed: reviewed}

      {kind, stanza} when is_boolean(stanza) ->
        with {:ok, stanza_type} <- stanza_type(correction["stanza_type"]) do
          %{
            id: id,
            text: text,
            kind: kind,
            aside: aside,
            stanza: stanza,
            stanza_type: stanza_type,
            reviewed: reviewed
          }
        else
          :error -> nil
        end

      _not_a_mark ->
        nil
    end
  end

  defp correction(_correction), do: nil

  defp stanza_type(nil), do: {:ok, nil}
  defp stanza_type(type), do: if(type in Stanzas.types(), do: {:ok, type}, else: :error)
end
