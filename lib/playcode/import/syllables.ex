defmodule Playcode.Import.Syllables do
  @moduledoc """
  The metrical syllables of a verse line in Spanish, French or English (`count/2`).

  Spanish: phonological syllables (a diphthong, hiatus between strong vowels, an accented weak
  vowel breaks a diphthong, the silent u of que and gui), synalepha between words (the
  conjunction y is a vowel word), and the last word's stress (+1 aguda, −1 esdrújula). French:
  vowel groups, a mute e elided before a vowel and silent at the line's end, -ent mute in verbs
  only, h aspiré, the classical dieresis. English: vowel groups less a silent e, -ed and -es.
  A poet's licences are not guessed, so a line can be a syllable or two off.
  """

  @strong ~w(a e o á é ó í ú à è ò â ê ô ä ë ö ü)
  @es_vowels @strong ++ ~w(i u ü)
  @accented ~w(á é í ó ú)
  @es_open_endings ~w(a e i o u n s)

  @fr_vowels String.codepoints("aeiouyàâäéèêëîïôöùûüœæ")
  @fr_h_aspire ~w(hasard haine hai honte hors haut hard harang hâte hât héros hérissé hameau
                  hache haill halte hanche hargne harpe hennir heurt hibou hideu hon huit hurl
                  hutte hall hamac hareng)
  @fr_h_sounded ~w(honneur honnête honor horreur horribl horizon hommage homme honorabl)
  @fr_ent_sounded ~w(moment souvent content comment sentiment serment tourment argent présent
                     absent vent dent gent lent cent torrent parent rapidement seulement autrement
                     vraiment justement innocent violent prudent client accident élément jugement
                     commandement châtiment monument instrument firmament tellement doucement
                     aisément promptement hautement fortement ardent puissant torment consent
                     talent patient orient occident excellent)

  @doc "A line's syllables in `language`, a play's language code; nil for one it cannot count."
  def count(text, "es"), do: es_count(text)
  def count(text, "fr"), do: fr_count(text)
  def count(text, "en"), do: en_count(text)
  def count(_text, _language), do: nil

  defp words(text) do
    text = text |> String.downcase() |> String.replace("’", "'")
    text = String.replace(text, ~r/\(\(|\)\)|<<|>>/u, " ")
    ~r/[a-záéíóúüñàèìòùâêîôûäëïöçœæ']+/u |> Regex.scan(text) |> List.flatten()
  end

  defp es_count(text) do
    case words(text) do
      [] ->
        0

      words ->
        counts = Enum.map(words, &length(es_nuclei(&1)))

        synalephas =
          Enum.zip([words, tl(words), tl(counts)])
          |> Enum.count(fn {before, word, count} -> count > 0 and synalepha?(before, word) end)

        last = words |> Enum.reverse() |> Enum.find(&(es_nuclei(&1) != []))
        Enum.sum(counts) - synalephas + if(last, do: es_stress_shift(last), else: 0)
    end
  end

  defp synalepha?(before, word) do
    before = String.replace(before, "'", "")
    word = String.replace(word, "'", "")

    before != "" and word != "" and (String.last(before) in @es_vowels or before == "y") and
      opens_with_vowel?(word)
  end

  defp opens_with_vowel?("y"), do: true

  defp opens_with_vowel?(word) do
    case String.codepoints(word) do
      [letter | _] when letter in @es_vowels -> true
      ["h", letter | _] when letter in @es_vowels -> true
      _ -> false
    end
  end

  defp es_stress_shift(word) do
    letters = es_letters(word)
    nuclei = es_nuclei(word)

    stressed =
      Enum.find_index(nuclei, fn {from, to} ->
        Enum.any?(from..(to - 1)//1, &(elem(letters, &1) in @accented))
      end)

    cond do
      nuclei == [] -> 0
      length(nuclei) == 1 -> 1
      stressed -> 1 - (length(nuclei) - 1 - stressed)
      elem(letters, tuple_size(letters) - 1) in @es_open_endings -> 0
      true -> 1
    end
  end

  defp es_letters(word) do
    word
    |> String.replace("'", "")
    |> String.replace(~r/(?<=[qg])u(?=[eéií])/u, "_")
    |> String.codepoints()
    |> List.to_tuple()
  end

  defp es_nuclei(word) do
    case String.replace(word, "'", "") do
      "y" -> [{0, 1}]
      _ -> nuclei(es_letters(word), 0, [])
    end
  end

  defp nuclei(letters, at, found) when at >= tuple_size(letters), do: Enum.reverse(found)

  defp nuclei(letters, at, found) do
    if opens_nucleus?(letters, at) do
      to = nucleus_end(letters, at + 1)
      nuclei(letters, to, [{at, to} | found])
    else
      nuclei(letters, at + 1, found)
    end
  end

  defp opens_nucleus?(letters, at) do
    letter = elem(letters, at)
    last = tuple_size(letters) - 1

    letter in @es_vowels or
      (letter == "y" and (at == last or elem(letters, at + 1) not in @es_vowels) and at > 0 and
         elem(letters, at - 1) in @es_vowels)
  end

  defp nucleus_end(letters, at) when at >= tuple_size(letters), do: at

  defp nucleus_end(letters, at) do
    before = elem(letters, at - 1)
    letter = elem(letters, at)
    last = tuple_size(letters) - 1
    after_h = at < last and elem(letters, at + 1)

    cond do
      letter == "h" and after_h in @es_vowels ->
        if before in @strong and after_h in @strong,
          do: at,
          else: nucleus_end(letters, at + 2)

      letter not in @es_vowels and not (letter == "y" and at == last) ->
        at

      before in @strong and letter in @strong ->
        at

      true ->
        nucleus_end(letters, at + 1)
    end
  end

  defp fr_count(text) do
    words = words(text)

    words
    |> Enum.zip(Enum.drop(words, 1) ++ [nil])
    |> Enum.map(fn {word, next} ->
      parts = word |> String.split("'") |> Enum.reject(&(&1 == ""))
      last = length(parts) - 1

      parts
      |> Enum.with_index(fn part, at -> fr_part(part, at == last, next) end)
      |> Enum.sum()
    end)
    |> Enum.sum()
  end

  defp fr_part(part, last_part?, next) do
    part = String.replace(part, ~r/(?<=[qg])u(?=[eéèêiy])/u, "")
    count = length(Regex.scan(~r/[aeiouyàâäéèêëîïôöùûüœæ]+/u, part)) + fr_dieresis(part)
    mute = fr_mute?(part)
    elides_before_next = next != nil and opens_with_vowel_or_h?(next) and not h_aspire?(next)

    cond do
      count == 0 ->
        0

      mute and count > 1 and last_part? ->
        if next == nil or (elides_before_next and not String.ends_with?(part, ["es", "ent"])),
          do: count - 1,
          else: count

      mute and count == 1 and last_part? and String.ends_with?(part, "e") and elides_before_next ->
        count - 1

      true ->
        count
    end
  end

  defp fr_mute?(part) do
    Regex.match?(~r/[^aeiouyàâäéèêëîïôöùûüœæ]e(s)?$/u, part) or
      (Regex.match?(~r/[^aeiouyàâäéèêëîïôöùûüœæ]ent$/u, part) and String.length(part) > 4 and
         part not in @fr_ent_sounded and
         not (String.ends_with?(part, "ment") and
                not String.ends_with?(part, ["aiment", "oiment"])))
  end

  defp opens_with_vowel_or_h?(word), do: String.first(word) in ["h" | @fr_vowels]

  defp h_aspire?(word) do
    word = word |> String.split("'") |> List.last()
    String.starts_with?(word, @fr_h_aspire) and not String.starts_with?(word, @fr_h_sounded)
  end

  defp fr_dieresis(part) do
    length(Regex.scan(~r/(?<![qg])(?:i[aoâ]|ao|u[aâé]|ué)/u, part)) +
      length(Regex.scan(~r/[^aeiouy][rl]i(?:er|é|ez|ons)/u, part)) +
      one_if(Regex.match?(~r/(?<![qg])uer$|(?<![qg])uez$/u, part)) +
      one_if(
        Regex.match?(~r/[td]i(?:er|é|ée|és|ées)$/u, part) and
          not String.ends_with?(part, ["tié", "itié"])
      )
  end

  defp one_if(true), do: 1
  defp one_if(false), do: 0

  defp en_count(text) do
    text
    |> words()
    |> Enum.map(fn word ->
      if String.ends_with?(word, ["'d", "'st"]),
        do: word |> String.split("'") |> hd() |> en_word() |> max(1),
        else: en_word(word)
    end)
    |> Enum.sum()
  end

  defp en_word(word) do
    case String.replace(word, "'", "") do
      "" ->
        0

      word ->
        count = length(Regex.scan(~r/[aeiouy]+/, word))

        count =
          if String.ends_with?(word, "e") and not String.ends_with?(word, ["le", "ee", "ye"]) and
               count > 1,
             do: count - 1,
             else: count

        count =
          if String.ends_with?(word, "ed") and count > 1 and
               not String.ends_with?(word, ["ted", "ded"]),
             do: count - 1,
             else: count

        count =
          if String.ends_with?(word, "es") and count > 1 and
               not Regex.match?(~r/(s|x|z|ch|sh|ce|ge)es$/, word),
             do: count - 1,
             else: count

        max(count, 1)
    end
  end
end
