defmodule Playcode.Import.TextFromWord do
  @moduledoc """
  The review of a play's text from Word, typed with no tags or premarked, and the premarked
  text it all comes to, as `WordParser` reads it. An unmarked file's pieces (`Piece`) are
  what `LayoutGuesser` proposes and `MeasureCheck` doubts
  (`propose/2`); a premarked file's are its tagged segments
  (`tagged/1`).

  A review can move the first heading, so what is front matter is worked out again after
  each. Words said aside in parentheses of their own, `(((…)))`, are an aside of `(…)`, as
  `WordParser` reads them, and are written back `(( (…) ))`, the punctuation after them outside
  the aside, on its verse. Until it is imported the review lives in the browser (`KeptReview`).
  """

  alias Playcode.Import.{LayoutGuesser, MeasureCheck, Piece, WordParser}
  alias Playcode.PlayContent.Stanzas
  require Piece

  @wrapped_prose 100
  @max_bytes 5_000_000

  @doc "The most text, in bytes, a review reads."
  def max_bytes, do: @max_bytes

  def propose(paragraphs, language) do
    paragraphs
    |> LayoutGuesser.guess()
    |> Enum.with_index()
    |> Enum.flat_map(fn {pieces, line} -> Enum.map(pieces, &Map.put(&1, :line, line)) end)
    |> Enum.with_index(fn piece, id ->
      struct!(
        Piece,
        Map.merge(piece, %{
          id: id,
          reviewed: false,
          front_matter: false,
          stanza: false,
          stanza_type: nil,
          proposed_kind: piece.kind,
          proposed_aside: piece.aside,
          source: :rules
        })
      )
    end)
    |> MeasureCheck.doubt(language)
    |> MeasureCheck.doubt_prose(language)
    |> mark_front_matter()
  end

  @doc "A paragraph's text as the premarked reading takes it: tabs and breaks are spaces."
  def text(paragraph),
    do: paragraph.runs |> Enum.map_join(& &1.text) |> String.replace(~r/[\t\n]/, " ")

  @doc "How the paragraphs read: `{:premarked, tags}` when they hold tags, else `{:unmarked, 0}`."
  def format(paragraphs) do
    case paragraphs |> Enum.map(&WordParser.tag_count(text(&1))) |> Enum.sum() do
      0 -> {:unmarked, 0}
      tags -> {:premarked, tags}
    end
  end

  @doc "The paragraphs read as `format`; `language`, the play's, is what an unmarked text is measured in."
  def read(:unmarked, paragraphs, language), do: propose(paragraphs, language)
  def read(:premarked, paragraphs, _language), do: tagged(paragraphs)

  @doc """
  A premarked text's pieces: each segment `WordParser` reads, of its tag's kind (`source:
  :tag`), or, with no tag, of the kind the rules propose for its paragraph (`:untagged`),
  written as typed until it is reviewed. The import's checks, not the rules, say what is
  wrong with it, so no piece is a doubt. `{M}` is a mark on the verse after it, on its line
  or a later one; with no verse after it, it marks nothing.
  """
  def tagged(paragraphs) do
    segments =
      for {paragraph, line} <- Enum.with_index(paragraphs),
          {tag, words} <- WordParser.segments(text(paragraph)),
          do: {line, tag, words}

    proposals =
      if Enum.any?(segments, &match?({_line, :text, _words}, &1)),
        do: proposals(paragraphs),
        else: %{}

    segments
    |> stanza_on_its_verse()
    |> Enum.with_index(fn {line, tag, words, stanza}, id ->
      piece = tagged_piece(tag, words, Map.get(proposals, line))

      struct!(
        Piece,
        Map.merge(piece, %{
          id: id,
          line: line,
          stanza: stanza,
          stanza_type: nil,
          sure: true,
          reviewed: false,
          front_matter: false
        })
      )
    end)
    |> mark_front_matter()
  end

  defp stanza_on_its_verse(segments) do
    {segments, _open?} =
      Enum.flat_map_reduce(segments, false, fn
        {_line, :stanza, _words}, _open? ->
          {[], true}

        {line, tag, words}, open? ->
          spoken? = tag != :text and Piece.is_spoken(Piece.of_segment(tag))
          {[{line, tag, words, open? and spoken?}], open? and not spoken?}
      end)

    segments
  end

  defp tagged_piece(:text, words, proposal) do
    %{kind: kind, reasons: reasons} = proposal || %{kind: :v, reasons: []}

    %{
      text: words,
      kind: kind,
      aside: false,
      reasons: reasons,
      proposed_kind: kind,
      proposed_aside: false,
      source: :untagged
    }
  end

  defp tagged_piece(tag, words, _proposal) do
    kind = Piece.of_segment(tag)
    {aside, words} = if Piece.is_spoken(kind), do: aside_words(words), else: {false, words}

    %{
      text: words,
      kind: kind,
      aside: aside,
      reasons: [],
      proposed_kind: kind,
      proposed_aside: aside,
      source: :tag
    }
  end

  defp aside_words(words) do
    case Regex.run(~r/^\(\((.+?\)*)\)\)$/s, words) do
      [_, inner] ->
        if String.contains?(inner, ["((", "))"]),
          do: {false, words},
          else: {true, String.trim(inner)}

      nil ->
        {false, words}
    end
  end

  defp proposals(paragraphs) do
    paragraphs
    |> Enum.map(fn paragraph ->
      %{paragraph | runs: Enum.map(paragraph.runs, &%{&1 | text: WordParser.untagged(&1.text)})}
    end)
    |> LayoutGuesser.guess()
    |> Enum.with_index()
    |> Map.new(fn {pieces, line} -> {line, List.first(pieces)} end)
  end

  @doc """
  Gives the piece `kind:`, `aside:`, `stanza:` and/or `stanza_type:`, and marks it reviewed;
  `[]` confirms it. A piece keeps its stanza mark whatever its kind, unused on one that is not
  a verse, for when it is a verse again.
  """
  def review(pieces, id, changes) when is_integer(id) and id >= 0 and id < length(pieces) do
    pieces
    |> List.update_at(id, fn piece ->
      kind = Keyword.get(changes, :kind, piece.kind)
      aside = Piece.is_spoken(kind) and Keyword.get(changes, :aside, piece.aside)
      stanza = Keyword.get(changes, :stanza, piece.stanza)
      stanza_type = Keyword.get(changes, :stanza_type, piece.stanza_type)
      source = if piece.source == :untagged, do: :tag, else: piece.source

      %{
        piece
        | kind: kind,
          aside: aside,
          stanza: stanza,
          stanza_type: stanza_type,
          reviewed: true,
          source: source
      }
    end)
    |> mark_front_matter()
  end

  def review(pieces, _id, _changes), do: pieces

  @doc """
  The type of the stanza piece `id` opens given down to the stanzas after it that have
  none, up to the first that has one (`Stanzas.fill_down/2`). The stanzas it reaches are not
  marked reviewed: their warnings stay open.
  """
  def fill_stanza_type(pieces, id) do
    stanzas = Enum.filter(pieces, &Piece.opens_stanza?/1)

    case Enum.find_index(stanzas, &(&1.id == id)) do
      nil ->
        pieces

      from ->
        types =
          stanzas
          |> Enum.map(& &1.stanza_type)
          |> Stanzas.fill_down(from)
          |> Enum.zip_with(stanzas, &{&2.id, &1})
          |> Map.new()

        Enum.map(pieces, &%{&1 | stanza_type: Map.get(types, &1.id, &1.stanza_type)})
    end
  end

  @doc """
  The types of the stanzas the review gives one, by the line of the premarked text their
  `{M}` is on, as `WordParser.import_content/3` takes them: a list per line, one type per
  `{M}` in order, `nil` for a stanza with none. A line whose stanzas all have none is left out.
  """
  def stanza_types(pieces) do
    by_id = Map.new(pieces, &{&1.id, &1})

    for {{_text, ids}, line} <- Enum.with_index(premarked_lines(pieces)),
        types = for(id <- ids, Piece.opens_stanza?(by_id[id]), do: by_id[id].stanza_type),
        Enum.any?(types),
        into: %{},
        do: {line, types}
  end

  defp mark_front_matter(pieces) do
    first = Enum.find_index(pieces, &Piece.is_heading(&1.kind))
    Enum.map(pieces, &%{&1 | front_matter: first != nil and &1.id < first})
  end

  @doc "The premarked text the import reads."
  def premarked(pieces), do: pieces |> premarked_lines() |> Enum.map_join("\n", &elem(&1, 0))

  @doc """
  The premarked text line by line, each with the ids of the pieces it holds. A premarked
  file keeps its lines, blank ones included, so the import's line numbers are its own.
  """
  def premarked_lines(pieces) do
    if Enum.all?(pieces, &(&1.source == :rules)),
      do: proposed_lines(pieces),
      else: tagged_lines(pieces)
  end

  defp proposed_lines(pieces) do
    {front, play} = Enum.split_with(pieces, & &1.front_matter)

    front_lines =
      front
      |> Enum.chunk_by(& &1.line)
      |> Enum.map(&{Enum.map_join(&1, " ", fn p -> p.text end), ids(&1)})

    {play_lines, _before} =
      play
      |> Enum.chunk_by(& &1.line)
      |> Enum.flat_map(&split_headings/1)
      |> carry_marks()
      |> Enum.map_reduce(nil, fn line, before ->
        {{premarked_line(line, before), ids(line)}, line}
      end)

    front_lines ++ play_lines
  end

  defp tagged_lines([]), do: []

  defp tagged_lines(pieces) do
    by_line = Enum.group_by(pieces, & &1.line)

    for line <- 0..List.last(pieces).line do
      line_pieces = Map.get(by_line, line, [])
      {Enum.map_join(line_pieces, " ", &as_typed/1), ids(line_pieces)}
    end
  end

  defp as_typed(%{source: :untagged} = piece), do: piece.text
  defp as_typed(piece), do: with_tag(piece)

  defp ids(pieces), do: Enum.map(pieces, & &1.id)

  defp split_headings(line) do
    line
    |> Enum.chunk_while(
      [],
      fn piece, acc ->
        if Piece.is_heading(piece.kind) or Enum.any?(acc, &Piece.is_heading(&1.kind)),
          do: {:cont, Enum.reverse(acc), [piece]},
          else: {:cont, [piece | acc]}
      end,
      &{:cont, Enum.reverse(&1), []}
    )
    |> Enum.reject(&(&1 == []))
  end

  defp carry_marks(lines) do
    {lines, left} =
      Enum.flat_map_reduce(lines, [], fn line, carried ->
        cond do
          Enum.any?(line, &Piece.is_spoken(&1.kind)) ->
            {[carried ++ line], []}

          Enum.any?(line, &(&1.kind == :mark)) ->
            {marks, rest} = Enum.split_with(line, &(&1.kind == :mark))
            {Enum.reject([rest], &(&1 == [])), carried ++ marks}

          true ->
            {[line], carried}
        end
      end)

    Enum.reject(lines ++ [left], &(&1 == []))
  end

  defp premarked_line([piece], before) when piece.kind == :pr and is_list(before) do
    last = List.last(before)

    if last.kind == :pr and last.line == piece.line - 1 and
         String.length(last.text) <= @wrapped_prose and
         String.length(piece.text) <= @wrapped_prose,
       do: words(piece),
       else: with_tag(piece)
  end

  defp premarked_line(line, _before), do: Enum.map_join(line, " ", &with_tag/1)

  defp with_tag(piece),
    do: stanza_mark(piece) <> "{#{Piece.tag(piece.kind)}}" <> words(piece)

  defp stanza_mark(piece), do: if(Piece.opens_stanza?(piece), do: "{M}", else: "")

  defp words(%{aside: true, text: "(" <> _ = text}) do
    case Regex.run(~r/^(.*\))([.,;:!?–—]+)$/su, text, capture: :all_but_first) do
      [said, punctuation] -> "(( #{said} ))#{punctuation}"
      nil -> "(( #{text} ))"
    end
  end

  defp words(%{aside: true, text: text}), do: "((#{text}))"
  defp words(%{text: text}), do: text

  @doc "For the activity log: the counts, and each correction with what it was proposed as."
  def summary(pieces) do
    corrections =
      for piece <- pieces, piece.reviewed, corrected?(piece) do
        %{
          from: label(piece.proposed_kind, piece.proposed_aside),
          to: label(piece.kind, piece.aside),
          doubted: proposed_doubt?(piece),
          reasons: Enum.map(piece.reasons, &reason_name/1)
        }
      end

    %{
      pieces: length(pieces),
      doubted: Enum.count(pieces, &proposed_doubt?/1),
      reviewed: Enum.count(pieces, & &1.reviewed),
      doubted_corrected: Enum.count(corrections, & &1.doubted),
      undoubted_corrected: Enum.count(corrections, &(not &1.doubted)),
      corrections: corrections
    }
  end

  defp corrected?(piece),
    do: piece.kind != piece.proposed_kind or piece.aside != piece.proposed_aside

  defp proposed_doubt?(piece), do: not (piece.sure or piece.front_matter)

  defp label(kind, true), do: "#{kind} aside"
  defp label(kind, false), do: to_string(kind)

  defp reason_name({name, _value}), do: to_string(name)
  defp reason_name(name), do: to_string(name)
end
