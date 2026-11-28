defmodule Playcode.Import.UnmarkedText do
  @moduledoc """
  The review of a play's text from Word, typed with no tags or premarked, and the premarked
  text it all comes to, as `WordParser` reads it. An unmarked file's pieces are what
  `LayoutGuesser` proposes (`propose/1`); a premarked file's are its tagged segments
  (`tagged/1`).

  A piece is `%{id, line, text, kind, aside, sure, reasons, reviewed, front_matter,
  proposed_kind, proposed_aside, source}`: `id` is its place in the list, `line` the paragraph
  it came from, the proposed kind and aside tell a correction from a confirmation, and
  `source` says what gave its kind: `:rules`, a `:tag`, or the rules for text typed with no
  tag in a premarked file (`:untagged`). What comes before the first heading is front matter,
  written as typed and never a doubt; a review can move the first heading, so it is worked
  out again after each. Words said aside in parentheses of their own are written
  `(( (…) ))`: `WordParser` would end `(((…)))` at the first `))`, so a premarked file's
  `(((…)))` stays in the text as typed.

  The review lives in the browser until it is imported: `kept/1` is what the browser keeps
  of it, and `restore/3` checks what the browser gives back, every field, before reading the
  paragraphs again and putting back each correction whose piece still has the same text.
  """

  alias Playcode.Import.{LayoutGuesser, WordParser}

  @kinds ~w(speaker v vi vm vf pr stage mark scene act)a
  @spoken ~w(v vi vm vf pr)a
  @headings ~w(act scene)a
  @tags %{
    speaker: "P",
    v: "V",
    vi: "TI",
    vm: "TM",
    vf: "TF",
    pr: "PR",
    stage: "AC",
    mark: "AP",
    scene: "E",
    act: "A",
    stanza: "M"
  }
  @segment_kinds %{
    scene: :scene,
    stage_direction: :stage,
    aside: :mark,
    speaker: :speaker,
    verse: :v,
    verse_initial: :vi,
    verse_middle: :vm,
    verse_final: :vf,
    prose: :pr,
    stanza: :stanza,
    act: :act
  }
  @wrapped_prose 100
  @max_paragraphs 50_000
  @max_bytes 5_000_000

  @doc "The kinds a piece can be given, in the order the page offers them."
  def kinds, do: @kinds

  def spoken?(kind), do: kind in @spoken

  def tag(kind), do: Map.fetch!(@tags, kind)

  def propose(paragraphs) do
    paragraphs
    |> LayoutGuesser.guess()
    |> Enum.with_index()
    |> Enum.flat_map(fn {pieces, line} -> Enum.map(pieces, &Map.put(&1, :line, line)) end)
    |> Enum.with_index(fn piece, id ->
      piece
      |> Map.merge(%{
        id: id,
        reviewed: false,
        front_matter: false,
        proposed_kind: piece.kind,
        proposed_aside: piece.aside,
        source: :rules
      })
    end)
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

  def read(:unmarked, paragraphs), do: propose(paragraphs)
  def read(:premarked, paragraphs), do: tagged(paragraphs)

  @doc """
  A premarked text's pieces: each segment `WordParser` reads, of its tag's kind (`source:
  :tag`), or, with no tag, of the kind the rules propose for its paragraph (`:untagged`),
  written as typed until it is reviewed. The import's checks, not the rules, say what is
  wrong with it, so no piece is a doubt.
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
    |> Enum.with_index(fn {line, tag, words}, id ->
      tagged_piece(tag, words, Map.get(proposals, line))
      |> Map.merge(%{id: id, line: line, sure: true, reviewed: false, front_matter: false})
    end)
    |> mark_front_matter()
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
    kind = Map.fetch!(@segment_kinds, tag)
    {aside, words} = if spoken?(kind), do: aside_words(words), else: {false, words}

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
    case Regex.run(~r/^\(\(([^()].*[^()]|[^()])\)\)$/s, words) do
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

  def doubt?(piece), do: not (piece.sure or piece.reviewed or piece.front_matter)

  @doc "Gives the piece `kind:` and/or `aside:`, and marks it reviewed; `[]` confirms it."
  def review(pieces, id, changes) when is_integer(id) and id >= 0 and id < length(pieces) do
    pieces
    |> List.update_at(id, fn piece ->
      kind = Keyword.get(changes, :kind, piece.kind)
      aside = spoken?(kind) and Keyword.get(changes, :aside, piece.aside)
      source = if piece.source == :untagged, do: :tag, else: piece.source
      %{piece | kind: kind, aside: aside, reviewed: true, source: source}
    end)
    |> mark_front_matter()
  end

  def review(pieces, _id, _changes), do: pieces

  defp mark_front_matter(pieces) do
    first = Enum.find_index(pieces, &(&1.kind in @headings))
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
        if piece.kind in @headings or Enum.any?(acc, &(&1.kind in @headings)),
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
          Enum.any?(line, &spoken?(&1.kind)) ->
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

  defp with_tag(piece), do: "{#{tag(piece.kind)}}" <> words(piece)

  defp words(%{aside: true, text: "(" <> _ = text}), do: "(( #{text} ))"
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

  @doc "What the browser keeps of a review besides the paragraphs: the pieces reviewed."
  def kept(pieces) do
    for piece <- pieces, piece.reviewed, piece.kind in @kinds do
      %{id: piece.id, text: piece.text, kind: piece.kind, aside: piece.aside, reviewed: true}
    end
  end

  @doc """
  The paragraphs and corrections a browser kept, checked, as `{:ok, paragraphs, pieces}`;
  `:error` if anything in them is not what `WordLayout` and `kept/1` give.
  """
  def restore(format, paragraphs, corrections) when format in [:premarked, :unmarked] do
    with {:ok, paragraphs} <- paragraphs(paragraphs),
         {:ok, corrections} <- corrections(corrections) do
      {:ok, paragraphs, read(format, paragraphs, corrections)}
    end
  end

  @doc "The paragraphs read as `format`, with each correction (`kept/1`'s) whose piece is the same."
  def read(format, paragraphs, corrections) do
    Enum.reduce(corrections, read(format, paragraphs), fn correction, pieces ->
      case Enum.at(pieces, correction.id) do
        %{text: text} when text == correction.text ->
          pieces
          |> review(correction.id, kind: correction.kind, aside: correction.aside)
          |> List.update_at(correction.id, &%{&1 | reviewed: correction.reviewed})

        _ ->
          pieces
      end
    end)
  end

  defp paragraphs(list) when is_list(list) and length(list) <= @max_paragraphs do
    paragraphs = Enum.map(list, &paragraph/1)

    if Enum.all?(paragraphs) and text_bytes(paragraphs) <= @max_bytes,
      do: {:ok, paragraphs},
      else: :error
  end

  defp paragraphs(_list), do: :error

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

  defp corrections(list) when is_list(list) and length(list) <= @max_paragraphs * 10 do
    corrections = Enum.map(list, &correction/1)
    if Enum.all?(corrections), do: {:ok, corrections}, else: :error
  end

  defp corrections(_list), do: :error

  defp correction(%{
         "id" => id,
         "text" => text,
         "kind" => kind,
         "aside" => aside,
         "reviewed" => reviewed
       })
       when is_integer(id) and id >= 0 and is_binary(text) and is_boolean(aside) and
              is_boolean(reviewed) do
    case Enum.find(@kinds, &(Atom.to_string(&1) == kind)) do
      nil -> nil
      kind -> %{id: id, text: text, kind: kind, aside: aside, reviewed: reviewed}
    end
  end

  defp correction(_correction), do: nil
end
