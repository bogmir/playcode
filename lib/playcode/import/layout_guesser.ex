defmodule Playcode.Import.LayoutGuesser do
  @moduledoc """
  Guesses what each piece of an unmarked play text is from how the text is laid out.

      guess(paragraphs)

  `paragraphs` are `Playcode.Import.WordLayout`'s. The result has one list per paragraph, of
  pieces in reading order:

      %{kind: :speaker | :v | :vi | :vm | :vf | :pr | :stage | :mark | :act | :scene,
        text: "…", aside: false, sure: true, reasons: [:recurring_name]}

  `:vi`, `:vm` and `:vf` are the parts of a verse split between speeches, `:mark` the
  "(Aparte)" that opens an aside. `sure: false` asks for a look, and `reasons` say what the
  guess rests on, an atom or `{atom, value}` each, in the order they were found.

  The survey reads the whole file before any line: the short line openings that come back
  again and again are its speakers' names ("And   I would…", a word that opens many lines and
  is seldom set apart, is none), and its entrances say whether its stage directions are set
  in italics. The act heading is `WordParser.division_heading?/1`'s, which reads it untagged.

  Each paragraph is then read alone. The speaker's name at its start, set apart by a tab or a
  wide gap or alone on its line, is a name when the file repeats it or it is in capitals
  ("[SÉMIRAMIS]" is a name the editor supplied); followed by a single space, only a run of
  capitals is taken for one. The line's words are cut where a stage direction or an aside's
  mark interrupts them; italics that do not read as a stage direction stay in the words, as
  `<<…>>`. Without a bracket, a stage direction opens only with the verbs of entrance that are
  not everyday words ("Entre nous", "Sale el sol"). After "(Aparte)" the aside runs to a dash,
  or to the end of the paragraph; words in parentheses, not italic, that open or close the
  line are spoken aside, with the punctuation after them, and "(Aside words" may close lines
  later.

  Across paragraphs: a stage direction wraps onto the next paragraph. A name alone on its
  line opens the speech on the next line of words; in a file that sets names so, words on the
  name's own line were put there to continue the verse above. The usual gap after a name is
  the file's, or the name's own in a file that pads each name to line the speeches up. In a
  text that indents the lines of a speech, a line with no name and no indent is not part of
  one; in a text that does not, an indent says nothing. An aside opened by "(Aside)" or by a
  parenthesis runs on over the lines of the speech, to a stage direction or the closing
  parenthesis.

  A speech is the line that names its speaker and the lines after it, up to the next name or
  heading; a stage direction on a line of its own does not end it. Its layout settles what it
  can: a long paragraph is prose, an indented line or a run of short lines is verse, a line
  starting far to the right continues the verse above. Where the push to the right is small or
  missing, the lengths decide: two parts of one verse are together about as long as the lines
  around them. Prose typed with a paragraph mark at the end of every printed line gives itself
  away by a line opening in lower case, in a file whose verse opens every line with a capital,
  or by a line that fills the measure, in a file that is mostly such prose.

  A verse that the next speech continues is an initial part, or a middle one. Last, a short
  speech of one line, which the layout does not decide, is what the speeches around it are.
  """

  alias Playcode.Import.WordParser

  @wraps 70
  @continues 2
  @clearly_continues 6
  @metre 1.3
  @metre_with_more 0.8
  @metre_broken 1.6
  @metre_window 15
  @sure_run 3

  @gap ~r/\t[\t ]*| {2,}[\t ]*/u
  @recurs 3
  @name_shape ~r/^[\p{Lu}\d][^,;!?¿¡()\[\]]*$/u
  @caps_name ~r/^(?:\d+\.? |[IVX]+\.? )?[\p{Lu}][\p{Lu}.'’\-]*(?: [\p{Lu}\d][\p{Lu}.'’\-]*){0,3}$/u
  @capitals ~r/^[\p{Lu}][\p{Lu}.'’\-]*(?: [\p{Lu}][\p{Lu}.'’\-]*)*/u
  @after_name ~r/^[.:]?(?:\s+\S|\s*$)/u
  @aside_mark ~r/^[(\[]\s*(?:aparte|ap\.|aside|à part|a parte)(?:\b.{0,30})?[)\]][.:]?$/iu
  @bracketed ~r/^[(\[].*[)\]]\.?$/su
  @bracket_chunk ~r/\[[^\]]*\]\.?|\(\s*(?:[Aa]parte|[Aa]p\.|[Aa]side|[ÀàAa] part)(?:\b[^)]{0,30})?\)[.:]?/u
  @entrance ~r/^[(\[]?\s*(?:Enter|Re-enter|Exit|Exeunt|Sale|Salen|Entra|Entran|Vase|Vanse|Entre|Entrent|Sort|Sortent|Ils? sort(?:ent)?|Elles? sort(?:ent)?|Entrano|Esce|Escono)\b/u
  @english_entrance ~r/^(?:Enter|Re-enter|Exit|Exeunt)\b/u
  @plain_entrance ~r/^(?:Enter|Re-enter|Exit|Exeunt|Salen|Vase|Vanse|Entran|Entrent|Sortent|Entrano|Escono)\b/u
  @exit_tail ~r/^(?:Exit|Exeunt|Vase|Vanse|Sort|Sortent)\b.{0,40}$/u
  @open_parenthesis ~r/\(\s*[\p{Lu}¡¿][^()]*$/u
  @dash ~r/[–—]/u
  @parenthesis ~r/\([^()]*\)/u
  @punctuation ~r/^[.,;:!?–—]+$/u

  def guess(paragraphs) do
    texts = Enum.map(paragraphs, &chars/1)
    file = survey(texts)

    texts
    |> Enum.zip_with(paragraphs, &read_line(&1, &2, file))
    |> continue_stage()
    |> Enum.with_index()
    |> Map.new(fn {line, i} -> {i, line} end)
    |> openings()
    |> unindented_stage()
    |> spread_asides()
    |> group_speeches()
    |> decide_by_shape()
    |> link_split_verses()
    |> decide_the_rest()
    |> pieces()
  end

  defp chars(paragraph) do
    for run <- paragraph.runs,
        char <-
          run.text |> String.replace(" ", " ") |> String.replace("\n", "") |> String.graphemes(),
        do: {char, run.italic}
  end

  defp text_of(chars), do: Enum.map_join(chars, &elem(&1, 0))

  defp width(space),
    do: space |> String.graphemes() |> Enum.reduce(0, &if(&1 == "\t", do: &2 + 4, else: &2 + 1))

  defp survey(texts) do
    plains = Enum.map(texts, &(&1 |> text_of() |> String.trim()))

    openings = Enum.map(plains, &name_key/1)

    names =
      plains
      |> Enum.flat_map(&candidate/1)
      |> Enum.frequencies()
      |> Enum.filter(fn {name, times} ->
        times >= @recurs and
          times * 2 >= Enum.count(openings, &(&1 == name or String.starts_with?(&1, name <> " ")))
      end)
      |> MapSet.new(&elem(&1, 0))

    entrances =
      for {chars, plain} <- Enum.zip(texts, plains),
          entrance?(plain),
          do: Enum.any?(chars, &elem(&1, 1))

    set_apart =
      Enum.count(plains, fn plain ->
        match?([_, _], String.split(plain, @gap, parts: 2)) and
          Enum.any?(candidate(plain), &MapSet.member?(names, &1))
      end)

    %{
      names: names,
      gap_names: set_apart * 5 >= Enum.count(plains, &(&1 != "")),
      italic_stage: entrances == [] or Enum.count(entrances, & &1) * 2 >= length(entrances),
      parenthesis_stage: Enum.count(plains, &(&1 =~ ~r/^\(/u and &1 =~ @entrance)) >= 3
    }
  end

  defp candidate(plain) do
    [head | _] = String.split(plain, @gap, parts: 2)
    head = head |> String.trim() |> String.replace(~r/^\[(.+)\]$/u, "\\1")
    name = String.replace(head, ~r/[.:]$/u, "")
    if name_shaped?(name, head), do: [name_key(name)], else: []
  end

  defp name_shaped?(name, head) do
    name != "" and String.length(name) <= 30 and length(String.split(name)) <= 4 and
      name =~ @name_shape and (name == head or name == String.upcase(name)) and
      not (name =~ @entrance) and not WordParser.division_heading?(name) and
      not WordParser.scene_heading?(name)
  end

  defp name_key(name), do: name |> String.downcase() |> squeeze()

  defp read_line(chars, paragraph, file) do
    plain = chars |> text_of() |> String.trim()
    [head | rest] = String.split(plain, @gap, parts: 2)
    head = String.trim(head)
    rest = rest |> List.first("") |> String.trim()
    italic? = Enum.any?(chars, &elem(&1, 1))

    line = %{
      pieces: [],
      text: plain,
      hanging: paragraph.first_line < 0,
      centred: paragraph.align == "center",
      speaker: false,
      name_only: false,
      gap: nil,
      lead: 0,
      opens: false,
      push: 0,
      indented: false,
      words: nil,
      stage_only: false,
      whole_stage: false,
      heading: false,
      spaced_name: false,
      name: nil
    }

    {head, rest} =
      case Regex.run(~r/^(\[?(?:\d+\.\d+|[IVX]+\.\s?[ivx]+)\.?\]?)\s+(\S.*)$/su, plain) do
        [_, number, more] -> if stage_like?(more), do: {number, more}, else: {head, rest}
        nil -> {head, rest}
      end

    capital? = plain =~ ~r/^[\[⸢]?[\p{Lu}\d]/u

    after_heading = fn ->
      cond do
        rest == "" -> []
        stage_like?(rest) -> [piece(:stage, rest, true, :stage_after_heading)]
        true -> [piece(:stage, rest, false, :after_heading)]
      end
    end

    cond do
      plain == "" ->
        line

      capital? and WordParser.division_heading?(head) and stage_like?(rest) ->
        %{
          line
          | heading: true,
            pieces: [piece(:act, head, true, :act_heading) | after_heading.()]
        }

      capital? and WordParser.division_heading?(plain) ->
        %{line | heading: true, pieces: [piece(:act, plain, true, :act_heading)]}

      capital? and WordParser.scene_heading?(head) ->
        %{
          line
          | heading: true,
            pieces: [piece(:scene, head, true, :scene_heading) | after_heading.()]
        }

      file.italic_stage and
          Enum.all?(chars, fn {char, italic} -> italic or not (char =~ ~r/[\p{L}\p{N}]/u) end) ->
        %{line | stage_only: true, pieces: [piece(:stage, plain, true, :all_italic)]}

      entrance?(plain) and (plain =~ ~r/^[(\[]/u or not italic?) ->
        {sure, reason} =
          cond do
            plain =~ ~r/^[(\[]/u -> {true, :bracketed_entrance}
            plain =~ @english_entrance -> {true, :english_entrance}
            true -> {false, :entrance_verb}
          end

        %{
          line
          | stage_only: true,
            whole_stage: true,
            pieces: [piece(:stage, plain, sure, reason)]
        }

      plain =~ ~r/^\[[^\[\]]*\]\.?$/u and not (plain =~ @aside_mark) ->
        %{line | stage_only: true, pieces: [piece(:stage, plain, true, :whole_line_brackets)]}

      file.parenthesis_stage and plain =~ ~r/^\([^()]*\)\.?$/u and not (plain =~ @aside_mark) ->
        %{
          line
          | stage_only: true,
            pieces: [piece(:stage, plain, false, :whole_line_parentheses)]
        }

      true ->
        speech_line(line, chars, file)
    end
  end

  defp stage_like?(text), do: String.starts_with?(text, "[") or entrance?(text)

  defp entrance?(text),
    do: text =~ @plain_entrance or (text =~ ~r/^[(\[]/u and text =~ @entrance)

  defp speech_line(line, chars, file) do
    {space, chars} = Enum.split_while(chars, fn {char, _} -> String.trim(char) == "" end)
    text = text_of(chars)
    {name, name_sure, name_reason, rest, gap} = speaker(text, file)
    spaced_name = name != nil and String.starts_with?(text, name <> " ") and gap == 1
    chars = Enum.drop(chars, String.length(text) - String.length(rest))
    tokens = tokens(chars)
    words = for {:body, body} <- tokens, do: body
    spoken = words |> Enum.join(" ") |> squeeze()
    name_piece = if name, do: [piece(:speaker, name, name_sure, name_reason)], else: []
    lead = space |> text_of() |> width()

    %{
      line
      | pieces: name_piece ++ token_pieces(tokens),
        speaker: name != nil,
        name: name && name_key(name),
        name_only: name != nil and words == [],
        spaced_name: spaced_name and words != [],
        gap: gap,
        lead: lead,
        indented: name == nil and lead >= 2,
        stage_only: name == nil and words == [] and tokens != [],
        words:
          if(words != [],
            do: %{
              kind: nil,
              sure: true,
              reasons: [],
              length: String.length(spoken),
              capital: spoken =~ ~r/^[^\p{Ll}]/u,
              lower: spoken =~ ~r/^\p{Ll}/u,
              ends_open: String.replace(spoken, ~r/\s\d{1,4}$/u, "") =~ ~r/\p{L}$/u,
              opens_with_stage:
                match?([{:stage, _, _, _} | _], tokens) or match?([{:mark, _} | _], tokens),
              cont: false
            }
          )
    }
  end

  defp piece(kind, text, sure, reason, more \\ %{}) do
    Map.merge(
      %{kind: kind, text: squeeze(text), aside: false, sure: sure, reasons: List.wrap(reason)},
      more
    )
  end

  defp squeeze(text), do: text |> String.split() |> Enum.join(" ")

  defp speaker(text, file) do
    [_, head, gap, rest] = Regex.run(~r/^(.+?)(\t[\t ]*| {2,}[\t ]*|\s*$)(.*)$/su, text)
    head = String.trim(head)
    bare = String.replace(head, ~r/^\[(.+)\]$/u, "\\1")
    name = String.replace(bare, ~r/[.:]$/u, "")
    shaped? = name_shaped?(name, bare)
    key = name_key(name)
    name = if shaped? and bare != head, do: head, else: name

    cond do
      shaped? and MapSet.member?(file.names, key) ->
        {name, true, :recurring_name, rest, width(gap)}

      shaped? and bare =~ @caps_name and bare =~ ~r/\p{Lu}{2}/u ->
        {name, false, :capitals_set_apart, rest, width(gap)}

      shaped? and file.gap_names and gap != "" and rest != "" and length(String.split(name)) <= 3 ->
        {name, false, :set_apart_like_names, rest, width(gap)}

      true ->
        leading_capitals(text)
    end
  end

  defp leading_capitals(text) do
    with [run] <- Regex.run(@capitals, text),
         words = String.split(run, " "),
         candidates = for(n <- length(words)..1//-1, do: words |> Enum.take(n) |> Enum.join(" ")),
         name when name != nil <-
           Enum.find(
             candidates,
             &(String.replace_prefix(text, &1, "") =~ @after_name and
                 &1 =~ ~r/^[\p{Lu}][\p{Lu}.'’\-]+(?: [\p{Lu}][\p{Lu}.'’\-]+)*$/u)
           ) do
      rest = text |> String.replace_prefix(name, "") |> String.replace(~r/^[.:]/u, "")
      lead = rest |> String.replace(~r/\S.*$/su, "") |> width()
      {name, true, :capitals_name, rest, lead}
    else
      _ -> {nil, false, [], text, nil}
    end
  end

  defp tokens(chars) do
    spans = spans(chars)

    spans
    |> Enum.with_index()
    |> Enum.flat_map(fn {{text, italic}, i} ->
      trimmed = String.trim(text)

      last? =
        spans |> Enum.drop(i + 1) |> Enum.all?(fn {later, _} -> String.trim(later) == "" end)

      cond do
        trimmed == "" ->
          []

        italic and trimmed =~ @aside_mark ->
          [{:mark, trimmed}]

        italic and trimmed =~ @bracketed ->
          [{:stage, trimmed, true, :italic_bracketed}]

        italic and last? ->
          [{:stage, trimmed, false, :italic_at_end}]

        italic ->
          [{:body, emphasised(text)}]

        true ->
          roman_tokens(text)
      end
    end)
    |> merge_bodies()
  end

  defp spans(chars) do
    chars
    |> Enum.reduce([], fn
      {char, italic}, [{text, was} | rest] when was == italic ->
        [{text <> char, was} | rest]

      {char, italic}, [{text, was} | rest] ->
        if String.trim(char) == "",
          do: [{text <> char, was} | rest],
          else: [{char, italic}, {text, was} | rest]

      {char, italic}, [] ->
        [{char, italic}]
    end)
    |> Enum.reverse()
  end

  defp emphasised(text) do
    [_, lead, core, trail] = Regex.run(~r/^(\s*)(.*?)([\s.,;:!?]*)$/su, text)
    "#{lead}<<#{core}>>#{trail}"
  end

  defp roman_tokens(text) do
    with [_, before, tail] <- Regex.run(~r/^(.*\S)\s*\t[\t ]*(\S.*)$/su, text),
         true <- String.trim(tail) =~ @exit_tail do
      roman_chunks(before) ++
        [{:stage, String.trim(tail), true, :exit_after_tab}]
    else
      [_, before, tail] ->
        if before =~ ~r/[.!?;,–—]$/u and tail =~ ~r/^\p{Lu}[^()\[\]]{0,40}$/u,
          do: roman_chunks(before) ++ [{:stage, String.trim(tail), false, :after_tab}],
          else: roman_chunks(text)

      _ ->
        exit_at_end(text)
    end
  end

  defp exit_at_end(text) do
    with [_, before, tail] <- Regex.run(~r/^(.*[.!?–—])\s*(\S.*)$/su, text),
         true <- String.trim(tail) =~ @exit_tail do
      roman_chunks(before) ++ [{:stage, String.trim(tail), true, :exit_after_stop}]
    else
      _ -> roman_chunks(text)
    end
  end

  defp roman_chunks(text) do
    @bracket_chunk
    |> Regex.split(text, include_captures: true)
    |> Enum.flat_map(fn chunk ->
      trimmed = String.trim(chunk)

      cond do
        trimmed == "" ->
          []

        trimmed =~ @aside_mark ->
          [{:mark, trimmed}]

        String.starts_with?(trimmed, "[") and trimmed =~ @bracketed ->
          [{:stage, trimmed, trimmed =~ ~r/^\[\s*\p{Lu}/u, :in_brackets}]

        true ->
          [{:body, chunk}]
      end
    end)
  end

  defp merge_bodies([{:body, a}, {:body, b} | rest]), do: merge_bodies([{:body, a <> b} | rest])
  defp merge_bodies([token | rest]), do: [token | merge_bodies(rest)]
  defp merge_bodies([]), do: []

  defp token_pieces(tokens) do
    {pieces, _aside} =
      Enum.flat_map_reduce(tokens, nil, fn
        {:stage, text, sure, reason}, aside -> {[piece(:stage, text, sure, reason)], aside}
        {:mark, text}, _aside -> {[piece(:mark, text, true, :opens_aside)], text}
        {:body, body}, nil -> {spoken_pieces(body), nil}
        {:body, body}, mark -> {marked_aside(body, mark), nil}
      end)

    pieces
  end

  defp marked_aside(body, mark) do
    {aside, rest, reason} =
      case Regex.run(@dash, body, return: :index) do
        [{at, size}] ->
          {binary_part(body, 0, at + size),
           binary_part(body, at + size, byte_size(body) - at - size), {:aside_to_dash, mark}}

        nil ->
          {body, "", {:aside_to_end, mark}}
      end

    runs_on = if rest == "", do: %{runs_on: :mark}, else: %{}

    [
      words(aside, Map.merge(%{aside: true, sure: false, reasons: [reason]}, runs_on))
      | spoken_pieces(rest)
    ]
  end

  defp spoken_pieces(body) do
    case Regex.run(~r/^(\s*)(\(\p{Ll}[^()]{0,45}\)\.?)(.*)$/su, body) do
      [_, _, direction, rest] ->
        [piece(:stage, direction, false, :lower_parenthesis) | spoken_chunks(rest)]

      nil ->
        spoken_chunks(body)
    end
  end

  defp spoken_chunks(body) do
    chunks = Regex.split(@parenthesis, body, include_captures: true)
    edges = [0, length(chunks) - 1]

    chunks
    |> Enum.with_index()
    |> Enum.map(fn {chunk, i} ->
      alone? = chunks |> List.delete_at(i) |> Enum.all?(&(String.trim(&1) =~ ~r/^[.,;:!?–—]*$/u))

      edge? =
        Enum.all?(Enum.take(chunks, i), &(String.trim(&1) == "")) or
          Enum.all?(Enum.drop(chunks, i + 1), &(String.trim(&1) == "")) or i in edges

      aside? = chunk =~ ~r/^\(/u and (alone? or (edge? and chunk =~ ~r/^\(\s*[\p{Lu}¡¿]/u))
      {chunk, aside?}
    end)
    |> Enum.map_reduce(false, fn {chunk, aside?}, after_aside? ->
      aside? = aside? or (after_aside? and String.trim(chunk) =~ @punctuation)
      {{chunk, aside?}, aside?}
    end)
    |> elem(0)
    |> Enum.chunk_by(&elem(&1, 1))
    |> Enum.map(fn [{_, aside?} | _] = group ->
      text = Enum.map_join(group, &elem(&1, 0))

      if aside?,
        do: words(text, %{aside: true, sure: false, reasons: [:roman_parenthesis]}),
        else: words(text, %{})
    end)
    |> Enum.reject(&(&1.text == ""))
    |> open_parenthesis()
  end

  defp open_parenthesis(pieces) do
    with %{aside: false, text: text} = last <- List.last(pieces),
         [{at, _}] <- Regex.run(@open_parenthesis, text, return: :index) do
      before = binary_part(text, 0, at)
      opened = binary_part(text, at, byte_size(text) - at)

      aside =
        words(opened, %{
          aside: true,
          sure: false,
          reasons: [:open_parenthesis],
          runs_on: :parenthesis
        })

      Enum.drop(pieces, -1) ++
        Enum.reject([%{last | text: squeeze(before)}, aside], &(&1.text == ""))
    else
      _ -> pieces
    end
  end

  defp words(text, more), do: piece(:words, text, true, [], more)

  defp continue_stage(lines) do
    {lines, _open} =
      Enum.map_reduce(lines, false, fn line, open ->
        cond do
          open and line.pieces != [] and not line.speaker and not line.heading ->
            stage = piece(:stage, line.text, false, :stage_continues)

            {%{line | words: nil, stage_only: true, pieces: [stage]},
             not (line.text =~ ~r/[.\])]$/u)}

          line.whole_stage ->
            {line, not (line.text =~ ~r/[.\])]$/u)}

          true ->
            {line, false}
        end
      end)

    lines
  end

  defp openings(lines) do
    range = 0..(map_size(lines) - 1)//1
    named = for i <- range, lines[i].speaker, do: lines[i]
    own_line? = Enum.count(named, & &1.name_only) * 2 > length(named)
    common = fn gaps -> gaps |> Enum.frequencies() |> Enum.max_by(&elem(&1, 1)) |> elem(0) end
    gaps = for line <- named, line.words != nil, do: {line.name, line.gap}
    overall = if own_line? or gaps == [], do: 0, else: gaps |> Enum.map(&elem(&1, 1)) |> common.()

    by_name =
      if own_line?,
        do: %{},
        else:
          gaps
          |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
          |> Enum.filter(fn {_name, own} -> length(own) >= @recurs end)
          |> Map.new(fn {name, own} -> {name, common.(own)} end)

    usual = fn line -> Map.get(by_name, line.name, overall) end

    {lines, _pending} =
      Enum.reduce(range, {lines, false}, fn i, {lines, pending} ->
        line = lines[i]

        cond do
          own_line? and line.spaced_name ->
            stage = piece(:stage, line.text, false, :name_with_text)

            {Map.put(lines, i, %{
               line
               | speaker: false,
                 words: nil,
                 stage_only: true,
                 pieces: [stage]
             }), false}

          line.speaker and line.words != nil ->
            {Map.put(lines, i, %{line | opens: true, push: max(line.gap - usual.(line), 0)}),
             false}

          line.speaker ->
            {lines, true}

          line.heading ->
            {lines, false}

          pending and line.words != nil ->
            push = if line.lead >= 4, do: line.lead, else: 0
            {Map.put(lines, i, %{line | opens: true, push: push, indented: false}), false}

          true ->
            {lines, pending}
        end
      end)

    lines
  end

  defp unindented_stage(lines) do
    range = 0..(map_size(lines) - 1)//1
    inside = for i <- range, line = lines[i], line.words != nil, not line.opens, do: line
    indents? = inside != [] and Enum.count(inside, & &1.indented) * 5 >= length(inside) * 3

    Map.new(range, fn i ->
      line = lines[i]

      cond do
        not indents? ->
          {i, %{line | indented: false}}

        match?(
          %{
            words: %{length: length},
            opens: false,
            indented: false,
            pieces: [%{kind: :words, aside: false}]
          }
          when length <= @wraps,
          line
        ) ->
          [only] = line.pieces

          reason = if line.centred, do: :centred_plain, else: :no_name_no_indent
          stage = piece(:stage, only.text, false, reason)
          {i, %{line | words: nil, stage_only: true, pieces: [stage]}}

        true ->
          {i, line}
      end
    end)
  end

  defp spread_asides(lines) do
    {lines, _open} =
      Enum.reduce(0..(map_size(lines) - 1)//1, {lines, nil}, fn i, {lines, open} ->
        line = lines[i]
        turns? = open == :mark and line.text =~ ~r/^[–—-]/u
        open = if line.speaker or line.heading or turns?, do: nil, else: open
        interrupted? = Enum.any?(line.pieces, &(&1.kind in [:stage, :mark]))

        {line, open} =
          cond do
            open != nil and line.words != nil and not interrupted? ->
              pieces =
                Enum.map(line.pieces, fn
                  %{kind: :words} = piece ->
                    %{piece | aside: true, sure: false, reasons: [:aside_runs_on]}

                  piece ->
                    piece
                end)

              closed? = open == :parenthesis and String.contains?(line.text, ")")
              {%{line | pieces: pieces}, if(closed?, do: nil, else: open)}

            interrupted? ->
              {line, nil}

            true ->
              {line, open}
          end

        open =
          case List.last(line.pieces) do
            %{runs_on: kind} -> kind
            %{kind: :mark} -> :mark
            _ -> open
          end

        {Map.put(lines, i, line), open}
      end)

    lines
  end

  defp group_speeches(lines) do
    {lines, _} =
      Enum.reduce(0..(map_size(lines) - 1)//1, {lines, 0}, fn i, {lines, speech} ->
        line = lines[i]
        speech = if line.speaker or line.heading, do: i, else: speech
        {Map.put(lines, i, Map.put(line, :speech, speech)), speech}
      end)

    lines
  end

  defp word_lines(lines), do: for(i <- 0..(map_size(lines) - 1)//1, lines[i].words != nil, do: i)

  defp decide_by_shape(lines) do
    spoken = word_lines(lines)
    runs = runs(lines, spoken, true)
    {way, prose} = prose_speeches(lines, spoken)
    runs = if way == nil, do: runs(lines, spoken, false), else: runs
    alone = Map.new(spoken, &{&1, shape(lines[&1], runs[&1], prose[lines[&1].speech], way)})

    pushed? = fn i ->
      i != nil and lines[i].opens and lines[i].push >= @continues and
        lines[i].words.length <= @wraps and elem(alone[i], 0) != :pr
    end

    at = spoken |> Enum.with_index() |> Map.new()
    order = List.to_tuple(spoken)

    usual = fn i ->
      from = max(at[i] - @metre_window, 0)

      near =
        for n <- from..min(at[i] + @metre_window, tuple_size(order) - 1)//1,
            length = lines[elem(order, n)].words.length,
            length <= @wraps,
            do: length

      near |> Enum.sort() |> Enum.at(div(length(near) * 3, 4))
    end

    verse_around? = fn i ->
      near =
        for n <-
              max(at[i] - 2 * @metre_window, 0)..min(
                at[i] + 2 * @metre_window,
                tuple_size(order) - 1
              )//1,
            n != at[i],
            do: elem(order, n)

      near != [] and
        Enum.count(near, &(pushed?.(&1) or match?({:v, _, _}, alone[&1]))) * 2 >= length(near)
    end

    {lines, _} =
      Enum.reduce(spoken, {lines, nil}, fn i, {lines, before} ->
        line = lines[i]
        length = line.words.length
        later = at[i] + 1 < tuple_size(order) && elem(order, at[i] + 1)

        follows? =
          before != nil and line.opens and length <= @wraps and elem(alone[i], 0) != :pr and
            lines[before.at].speech != line.speech and
            not Enum.any?((before.at + 1)..(i - 1)//1, &lines[&1].heading)

        ratio = if follows?, do: (before.verse + 1 + length) / usual.(i)

        fits? =
          ratio != nil and ratio <= if(pushed?.(later || nil), do: @metre_with_more, else: @metre)

        gap = line.push

        {kind, sure, reasons, cont} =
          cond do
            pushed?.(i) and ratio != nil and ratio > @metre_broken ->
              {:v, false, [{:pushed_overlong, gap}], false}

            pushed?.(i) and (gap >= @clearly_continues or fits?) ->
              {:v, true, [{:pushed, gap}], true}

            pushed?.(i) ->
              {:v, false, [{:pushed_a_little, gap}], false}

            fits? and verse_around?.(i) ->
              {:v, false, [:fits_measure], true}

            true ->
              Tuple.insert_at(alone[i], 3, false)
          end

        {sure, reasons} =
          if kind == :v and line.hanging,
            do: {false, reasons ++ [:prose_indent]},
            else: {sure, reasons}

        verse = if cont, do: before.verse + 1 + length, else: length

        {update_in(lines[i].words, &%{&1 | kind: kind, sure: sure, reasons: reasons, cont: cont}),
         %{at: i, verse: verse}}
      end)

    lines
  end

  defp shape(line, run, prose, way) do
    cond do
      line.words.length > @wraps ->
        {:pr, not line.indented, [:long_paragraph]}

      prose != nil ->
        {:pr, elem(prose, 0), [elem(prose, 1)]}

      line.indented ->
        {:v, true, [:indented_line]}

      run != nil and run.indented ->
        {:v, true, [:run_indented]}

      run != nil ->
        {:v, run.size >= if(way == :capitals, do: 2, else: @sure_run), [{:short_run, run.size}]}

      true ->
        {nil, true, []}
    end
  end

  defp prose_speeches(lines, spoken) do
    inside = for i <- spoken, not lines[i].opens, not lines[i].speaker, do: lines[i].words
    lower = Enum.count(inside, & &1.lower)
    lengths = inside |> Enum.map(& &1.length) |> Enum.filter(&(&1 <= 100)) |> Enum.sort()
    measure = Enum.at(lengths, div(length(lengths) * 9, 10), 0)

    paragraphs = Enum.count(spoken, &(lines[&1].words.length > 100))

    way =
      cond do
        paragraphs * 10 >= length(spoken) -> :paragraphs
        inside == [] -> nil
        lower * 10 < length(inside) -> :capitals
        lower * 5 >= length(inside) and measure >= 60 -> :wrapped
        true -> nil
      end

    spoken
    |> Enum.group_by(&lines[&1].speech)
    |> Enum.flat_map(fn {speech, all} ->
      all = Enum.sort(all)
      lower? = all |> tl() |> Enum.any?(&lines[&1].words.lower)
      full = all |> Enum.drop(-1) |> Enum.filter(&(lines[&1].words.length * 5 >= measure * 4))
      runs_over? = Enum.any?(full, &lines[&1].words.ends_open)

      cond do
        length(all) < 2 ->
          []

        way == :capitals and lower? ->
          [{speech, {true, :lower_case_line}}]

        way == :wrapped and (lower? or runs_over?) ->
          [{speech, {true, :wrapped_prose}}]

        way == :wrapped and full != [] ->
          [{speech, {false, :long_lines_paused}}]

        true ->
          []
      end
    end)
    |> Map.new()
    |> then(&{way, &1})
  end

  defp runs(lines, spoken, capitals?) do
    short? = fn i ->
      lines[i].words.length <= @wraps and
        (lines[i].words.capital or lines[i].indented or not capitals?)
    end

    spoken
    |> Enum.filter(short?)
    |> Enum.chunk_while(
      [],
      fn
        i, [] ->
          {:cont, [i]}

        i, [last | _] = run ->
          if last == i - 1 and lines[last].speech == lines[i].speech and
               not lines[i].words.opens_with_stage,
             do: {:cont, [i | run]},
             else: {:cont, run, [i]}
      end,
      fn run -> {:cont, run, []} end
    )
    |> Enum.filter(&(length(&1) >= 2))
    |> Enum.flat_map(fn run ->
      info = %{size: length(run), indented: Enum.any?(run, &lines[&1].indented)}
      Enum.map(run, &{&1, info})
    end)
    |> Map.new()
  end

  defp link_split_verses(lines) do
    spoken = word_lines(lines)

    spoken
    |> Enum.zip([nil | spoken])
    |> Enum.reduce(lines, fn {i, before}, lines ->
      words = lines[i].words
      headed? = before != nil and Enum.any?((before + 1)..(i - 1)//1, &lines[&1].heading)

      cond do
        not words.cont ->
          lines

        before == nil or headed? or lines[before].words.kind == :pr ->
          update_in(
            lines[i].words,
            &%{&1 | kind: :vf, sure: false, reasons: &1.reasons ++ [:nothing_to_continue]}
          )

        true ->
          earlier = lines[before].words
          kind = if earlier.kind == :vf, do: :vm, else: :vi

          reasons =
            cond do
              kind == :vm -> earlier.reasons ++ [:continued_in_turn]
              words.sure -> [:next_starts_right]
              true -> [:next_may_continue]
            end

          lines
          |> put_in([i, :words, :kind], :vf)
          |> update_in(
            [before, :words],
            &%{&1 | kind: kind, sure: &1.sure and words.sure, reasons: reasons}
          )
      end
    end)
  end

  defp decide_the_rest(lines) do
    spoken = word_lines(lines)
    settled = Map.new(spoken, &{&1, lines[&1].words.kind})
    coarse = fn kind -> if kind == :pr, do: :pr, else: :v end
    {way, _} = prose_speeches(lines, spoken)
    usual = %{capitals: :v, wrapped: :pr, paragraphs: :pr}[way]
    trust = fn kind -> usual == nil or usual == kind end

    Enum.reduce(spoken, lines, fn i, lines ->
      if lines[i].words.kind == nil do
        update = from_neighbours(lines, spoken, settled, i, coarse, trust)
        update_in(lines[i].words, &Map.merge(&1, update))
      else
        lines
      end
    end)
  end

  defp from_neighbours(lines, spoken, settled, i, coarse, trust) do
    same_division? = fn j ->
      {from, to} = Enum.min_max([i, j])
      not Enum.any?(from..to//1, &lines[&1].heading)
    end

    near = fn candidates ->
      Enum.find(candidates, &(settled[&1] != nil and same_division?.(&1)))
    end

    before = spoken |> Enum.filter(&(&1 < i)) |> Enum.reverse() |> near.()
    later = spoken |> Enum.filter(&(&1 > i)) |> near.()
    kinds = for j <- [before, later], j != nil, do: coarse.(settled[j])

    case kinds do
      [kind, kind] -> %{kind: kind, sure: trust.(kind), reasons: [{:between, kind}]}
      [kind, _other] -> %{kind: kind, sure: false, reasons: [:between_verse_and_prose]}
      [kind] -> %{kind: kind, sure: false, reasons: [{:nearest, kind}]}
      [] -> %{kind: :v, sure: false, reasons: [:nothing_around]}
    end
  end

  defp pieces(lines) do
    for i <- 0..(map_size(lines) - 1)//1 do
      line = lines[i]

      Enum.map(line.pieces, fn
        %{kind: :words} = piece ->
          words = line.words

          %{
            piece
            | kind: words.kind,
              sure: piece.sure and words.sure,
              reasons: words.reasons ++ piece.reasons
          }
          |> Map.delete(:runs_on)

        piece ->
          Map.delete(piece, :runs_on)
      end)
    end
  end
end
