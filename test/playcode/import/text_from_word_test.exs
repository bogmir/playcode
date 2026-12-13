defmodule Playcode.Import.TextFromWordTest do
  @moduledoc """
  A play's text from Word as a researcher types it, with no premarking tags, or premarked:
  the premarked text `TextFromWord` proposes for it and the pieces it doubts, each rule on
  the layout that calls for it, what a review changes, and the review the browser keeps
  (`KeptReview`). The page is play_text_live_test.exs's.
  """
  use ExUnit.Case, async: true

  import Playcode.ImportHelpers, only: [docx_body: 1]

  alias Playcode.Import.{KeptReview, Piece, TextFromWord, WordLayout}

  # Names alone on their lines, verse at the margin opening with a capital, roman stage
  # directions: The Jew of Malta's layout.
  @scene [
    "[I.i]",
    "Enter BARABAS in his counting-house.",
    "BARABAS",
    "So that of thus much that return was made;",
    "And of the third part of the Persian ships",
    "There was the venture summed and satisfied.",
    "As for those Samnites, and the men of Uz,",
    "That bought my Spanish oils and wines of Greece,",
    "Here have I pursed their paltry silverlings.",
    "MERCHANT",
    "Barabas, thy ships are safe,",
    "Riding in Malta road; and all the merchants",
    "With other merchandise are safe arrived,",
    "And have sent me to know whether yourself",
    "Will come and custom them.",
    "BARABAS",
    "The ships are safe, thou say'st, and richly fraught?",
    "Why then go bid them come ashore,",
    "And bring with them their bills of entry.",
    "MERCHANT",
    "The very custom barely comes to more",
    "Than many merchants of the town are worth,",
    "And therefore far exceeds my credit, sir.",
    "BARABAS",
    "Go tell 'em the Jew of Malta sent thee, man;",
    "Tush, who amongst 'em knows not Barabas?",
    "MERCHANT",
    "I go."
  ]

  defp paragraph(text) when is_binary(text), do: paragraph([text])

  defp paragraph(runs) do
    runs =
      Enum.map(runs, fn
        {:italic, text} -> %{text: text, italic: true}
        text -> %{text: text, italic: false}
      end)

    %{runs: runs, indent: 0, first_line: 0, align: nil}
  end

  # The rules alone: the measure is play_text_live_test.exs's.
  defp propose(lines), do: lines |> Enum.map(&paragraph/1) |> TextFromWord.propose(nil)
  defp premarked(lines), do: lines |> propose() |> premarked_lines()
  defp premarked_lines(pieces), do: pieces |> TextFromWord.premarked() |> String.split("\n")

  defp doubts(lines),
    do: for(piece <- propose(lines), Piece.doubt?(piece), do: {piece.text, piece.reasons})

  describe "the premarked text proposed" do
    test "a name alone on its line opens the speech below it, under its scene" do
      assert Enum.take(premarked(@scene), 5) == [
               "{E}[I.i]",
               "{AC}Enter BARABAS in his counting-house.",
               "{P}BARABAS",
               "{V}So that of thus much that return was made;",
               "{V}And of the third part of the Persian ships"
             ]
    end

    test "a one-line reply that makes one verse's measure with the line before is a doubted split verse" do
      assert doubts(@scene) == [
               {"Tush, who amongst 'em knows not Barabas?", [:next_may_continue]},
               {"I go.", [:fits_measure]}
             ]
    end

    test "a name the file repeats is as sure with a full stop after it, or in an editor's brackets" do
      typed = Enum.join(@scene, "\n")

      for lines <- [
            typed |> String.replace(~r/^(BARABAS|MERCHANT)$/m, "\\1.") |> String.split("\n"),
            typed |> String.replace(~r/^(BARABAS|MERCHANT)\n/m, "[\\1]\t") |> String.split("\n")
          ] do
        speakers = for piece <- propose(lines), piece.kind == :speaker, do: piece

        assert length(speakers) == Enum.count(@scene, &(&1 in ["BARABAS", "MERCHANT"]))
        assert Enum.all?(speakers, & &1.sure)
      end
    end

    test "words pushed right on the name's line finish the verse the speech before began" do
      lines = @scene ++ ["BARABAS\t\t\tSo then, there's somewhat come.", "Sirrah, which way?"]

      assert Enum.slice(premarked(lines), -3..-1) == [
               "{TI}I go.",
               "{P}BARABAS {TF}So then, there's somewhat come.",
               "{V}Sirrah, which way?"
             ]

      refute List.keymember?(doubts(lines), "I go.", 0)
    end

    test "an exit after a tab at the end of a verse is a stage direction on its line" do
      lines = List.replace_at(@scene, 25, "Tush, who amongst 'em knows not Barabas?\tExit.")
      assert "{TI}Tush, who amongst 'em knows not Barabas? {AC}Exit." in premarked(lines)
    end

    test "an exit after the end of a sentence, at the end of the line, is a stage direction" do
      for typed <- [" Exit.", "Exit.", " – Exit."] do
        lines = List.replace_at(@scene, 25, "Tush, who amongst 'em knows not Barabas?" <> typed)

        assert Enum.any?(
                 premarked(lines),
                 &(&1 =~ ~r/^\{TI\}Tush.*Barabas\?( –)? \{AC\}Exit\.$/u)
               )
      end
    end

    test "a heading and the entrance typed after it are two paragraphs" do
      lines = ["[I.i] Enter BARABAS in his counting-house." | Enum.drop(@scene, 2)]

      assert Enum.take(premarked(lines), 2) ==
               ["{E}[I.i]", "{AC}Enter BARABAS in his counting-house."]
    end

    test "an act's heading is tagged, and what comes before the first heading is left as typed" do
      lines = ["THE JEW OF MALTA", "Christopher Marlowe", "ACT I" | @scene]

      assert Enum.take(premarked(lines), 4) ==
               ["THE JEW OF MALTA", "Christopher Marlowe", "{A}ACT I", "{E}[I.i]"]

      assert doubts(lines) == doubts(@scene)
    end

    test "an aside's mark on the name's line goes with the words said aside, which are doubted" do
      lines =
        @scene ++
          [
            "BARABAS\t(aside)",
            "These silly men mistake the matter clean.",
            "– Go, get thee gone."
          ]

      assert Enum.slice(premarked(lines), -3..-1) == [
               "{P}BARABAS",
               "{AP}(aside) {V}((These silly men mistake the matter clean.))",
               "{V}– Go, get thee gone."
             ]

      assert {"These silly men mistake the matter clean.", [_ | _]} =
               List.keyfind(doubts(lines), "These silly men mistake the matter clean.", 0)
    end

    test "where entrances are roman, italics inside a verse are emphasis" do
      lines = @scene ++ ["BARABAS", ["Hey, ", {:italic, "Rivo Castiliano"}, "! a man's a man."]]
      assert List.last(premarked(lines)) == "{V}Hey, <<Rivo Castiliano>>! a man's a man."
    end

    test "where entrances are in italics, a paragraph all in italics is a stage direction" do
      lines =
        List.replace_at(@scene, 1, [{:italic, "Enter BARABAS in his counting-house."}]) ++
          [[{:italic, "He kneels and counts his gold."}]]

      assert List.last(premarked(lines)) == "{AC}He kneels and counts his gold."
    end

    test "a speech with a line opening in lower case is prose broken into lines" do
      lines =
        @scene ++
          [
            "BARABAS",
            "I carried the broth that poisoned the nuns, and he and I,",
            "snickle hand too fast, strangled a friar."
          ]

      assert Enum.slice(premarked(lines), -2..-1) == [
               "{PR}I carried the broth that poisoned the nuns, and he and I,",
               "snickle hand too fast, strangled a friar."
             ]
    end

    test "prose lines a blank line parts keep their tags, so the parser does not join them" do
      lines =
        @scene ++
          [
            "BARABAS",
            "I carried the broth that poisoned the nuns, and he and I,",
            "",
            "snickle hand too fast, strangled a friar."
          ]

      assert Enum.slice(premarked(lines), -2..-1) == [
               "{PR}I carried the broth that poisoned the nuns, and he and I,",
               "{PR}snickle hand too fast, strangled a friar."
             ]
    end

    test "words said aside in their own parentheses keep them, set off from the aside's" do
      lines =
        @scene ++
          [
            "BARABAS",
            "Thus, loving neither, will I live with both,",
            "(Making a profit of my policy)"
          ]

      assert List.last(premarked(lines)) =~ "(( (Making a profit of my policy) ))"
    end

    test "an aside's mark with no words after it to go with stays in the text" do
      assert List.last(premarked(@scene ++ ["BARABAS\t(aside)"])) == "{AP}(aside)"
    end
  end

  describe "a review" do
    test "gives the piece its kind in the premarked text and settles its doubt" do
      pieces = propose(@scene)
      reply = Enum.find(pieces, &(&1.text == "I go."))

      reviewed = TextFromWord.review(pieces, reply.id, kind: :pr)

      assert List.last(premarked_lines(reviewed)) == "{PR}I go."

      assert for(piece <- reviewed, Piece.doubt?(piece), do: piece.text) ==
               ["Tush, who amongst 'em knows not Barabas?"]
    end

    test "of a piece that carries no doubt changes it too, aside included" do
      pieces = propose(@scene)
      verse = Enum.find(pieces, &(&1.text == "Go tell 'em the Jew of Malta sent thee, man;"))

      reviewed = TextFromWord.review(pieces, verse.id, aside: true)

      assert "{V}((Go tell 'em the Jew of Malta sent thee, man;))" in premarked_lines(reviewed)
    end

    test "counts what was corrected, by whether it carried a doubt" do
      pieces = propose(@scene)
      doubted = Enum.find(pieces, &Piece.doubt?/1)
      verse = Enum.find(pieces, &(&1.text == "Go tell 'em the Jew of Malta sent thee, man;"))

      summary =
        pieces
        |> TextFromWord.review(doubted.id, [])
        |> TextFromWord.review(verse.id, kind: :pr)
        |> TextFromWord.summary()

      assert %{pieces: 28, doubted: 2, doubted_corrected: 0, undoubted_corrected: 1} = summary

      assert summary.corrections == [
               %{from: "v", to: "pr", doubted: false, reasons: ["short_run"]}
             ]
    end
  end

  describe "a review kept in the browser" do
    defp through_json(data), do: data |> Jason.encode!() |> Jason.decode!()

    test "comes back as it was left" do
      paragraphs = Enum.map(@scene, &paragraph/1)
      pieces = TextFromWord.propose(paragraphs, "en")
      reply = Enum.find(pieces, &(&1.text == "I go."))
      reviewed = TextFromWord.review(pieces, reply.id, kind: :pr)

      assert {:ok, ^paragraphs, restored} =
               KeptReview.restore(
                 :unmarked,
                 through_json(paragraphs),
                 through_json(KeptReview.corrections(reviewed)),
                 "en"
               )

      assert restored == reviewed
    end

    test "comes back with the stanzas opened and closed in it" do
      paragraphs =
        Enum.map(["{e}Escena 1", "{p}FEBO {M}Uno,", "{v}dos,", "{v}tres."], &paragraph/1)

      pieces = TextFromWord.tagged(paragraphs)
      [uno, dos] = Enum.filter(pieces, &(&1.text in ["Uno,", "dos,"]))

      reviewed =
        pieces
        |> TextFromWord.review(uno.id, stanza: false)
        |> TextFromWord.review(dos.id, stanza: true, stanza_type: "quintilla")

      assert {:ok, _paragraphs, ^reviewed} =
               KeptReview.restore(
                 :premarked,
                 through_json(paragraphs),
                 through_json(KeptReview.corrections(reviewed)),
                 "es"
               )

      kept_before_the_mark = [
        %{"id" => uno.id, "text" => "Uno,", "kind" => "v", "aside" => false, "reviewed" => true}
      ]

      assert {:ok, _paragraphs, restored} =
               KeptReview.restore(
                 :premarked,
                 through_json(paragraphs),
                 kept_before_the_mark,
                 "es"
               )

      assert %{stanza: true, reviewed: true} = Enum.at(restored, uno.id)
    end

    test "comes back with the stanza types given down, on pieces not reviewed" do
      paragraphs =
        Enum.map(
          ["{e}Escena 1", "{p}FEBO {M}Uno,", "{v}dos,", "{M}tres,", "{v}cuatro."],
          &paragraph/1
        )

      pieces = TextFromWord.tagged(paragraphs)
      [uno, tres] = Enum.filter(pieces, &(&1.text in ["Uno,", "tres,"]))

      filled =
        pieces
        |> TextFromWord.review(uno.id, stanza_type: "redondilla")
        |> TextFromWord.fill_stanza_type(uno.id)

      assert %{stanza_type: "redondilla", reviewed: false} = Enum.at(filled, tres.id)

      assert {:ok, _paragraphs, ^filled} =
               KeptReview.restore(
                 :premarked,
                 through_json(paragraphs),
                 through_json(KeptReview.corrections(filled)),
                 "es"
               )
    end

    test "drops a correction whose piece no longer has its text" do
      paragraphs = Enum.map(@scene, &paragraph/1)
      pieces = TextFromWord.propose(paragraphs, "en")
      reply = Enum.find(pieces, &(&1.text == "I go."))

      kept = [
        %{
          "id" => reply.id,
          "text" => "I went.",
          "kind" => "pr",
          "aside" => false,
          "reviewed" => true
        }
      ]

      assert {:ok, _paragraphs, ^pieces} =
               KeptReview.restore(:unmarked, through_json(paragraphs), kept, "en")
    end

    test "is refused when a field is not what it should be" do
      paragraphs = through_json(Enum.map(@scene, &paragraph/1))

      good = %{
        "id" => 0,
        "text" => "[I.i]",
        "kind" => "scene",
        "aside" => false,
        "reviewed" => true
      }

      for {paragraphs, kept} <- [
            {paragraphs, [%{good | "kind" => "stanza"}]},
            {paragraphs, [%{good | "id" => -1}]},
            {paragraphs, [Map.delete(good, "aside")]},
            {paragraphs, "[]"},
            {[%{"runs" => [%{"text" => 1, "italic" => false}]}], []},
            {List.update_at(paragraphs, 0, &%{&1 | "indent" => "0"}), []},
            {%{}, []}
          ] do
        assert KeptReview.restore(:unmarked, paragraphs, kept, "en") == :error
      end
    end
  end

  describe "a premarked text" do
    alias Playcode.Import.WordParser

    # As in play_text_live_test.exs: a line of every kind the import warns of.
    @every_kind [
      "{e}Escena 1",
      "{p}FEBO {v}Uno.",
      "{R}Vase.",
      "{pr} FEBO",
      "{p}RICARDO {tf}¿No lo ves?",
      "Nota {p}FEBO {v}Dos.",
      "{p}FEBO {v}Hola ((aparte sin cerrar",
      "OBSERVACIONES:",
      "{p}RICARDO {ti}pues ¿qué te aflige?",
      "{e}Escena 2"
    ]

    @play_id Ecto.UUID.generate()

    defp tagged(lines),
      do: lines |> Enum.join("\n") |> WordLayout.paragraphs_from_text() |> TextFromWord.tagged()

    defp draft(text) do
      {:ok, draft} =
        WordParser.draft(
          WordParser.paragraphs_from_text(text),
          %Playcode.Catalogue.Play{id: @play_id, paratexts: []}
        )

      # A warning quotes its line as typed: `{pr} FEBO` comes back as `{PR}FEBO`.
      draft
      |> Map.take([:divisions, :paratexts, :warnings, :errors, :lines])
      |> Map.update!(:warnings, fn warnings -> Enum.map(warnings, &Map.delete(&1, :text)) end)
    end

    test "each tagged segment is a piece of the tag's kind, which the rules do not doubt" do
      assert [
               %{kind: :scene, text: "Escena 1", source: :tag, sure: true},
               %{kind: :speaker, text: "FEBO", line: 1},
               %{kind: :v, text: "Uno.", line: 1}
             ] = tagged(["{e}Escena 1\n{p}FEBO {v}Uno."])

      refute Enum.any?(tagged(["{e}Escena 1\n{p}FEBO {v}Uno."]), &Piece.doubt?/1)
    end

    test "text with no tag is a piece of its own, kind proposed by the rules, left untagged" do
      pieces = tagged(["{e}Escena 1", "Nota {p}FEBO {v}Dos.", "Enter BARABAS."])

      assert %{source: :untagged, kind: :stage} =
               Enum.find(pieces, &(&1.text == "Enter BARABAS."))

      assert %{source: :untagged} = Enum.find(pieces, &(&1.text == "Nota"))
      assert pieces |> TextFromWord.premarked() =~ "\nEnter BARABAS."
    end

    # {M} used to be a piece of its own, kept as typed even with no verse after it. Since
    # 2026-12-12 it is a mark on the verse it opens, so one with no verse after it marks nothing.
    test "words wholly said aside are an aside piece; {M} marks the verse after it" do
      pieces = tagged(["{e}Escena 1\n{p}FEBO\n{m}\n{v}((Dos))\n{v}Tres\n{m}"])

      assert [_, _, %{kind: :v, text: "Dos", aside: true, stanza: true}, %{stanza: false}] =
               pieces

      assert TextFromWord.premarked(pieces) == "{E}Escena 1\n{P}FEBO\n\n{M}{V}((Dos))\n{V}Tres"
    end

    test "{M} after a verse's empty tag at the end of a line marks the next verse" do
      assert [_, %{kind: :speaker}, %{text: "uno", stanza: true}, %{text: "dos", stanza: false}] =
               tagged(["{e}Escena 1", "{p}FEBO {v} {M}", "{v}uno", "{v}dos"])
    end

    test "reviewing a piece with no tag gives it one" do
      pieces = tagged(["{e}Escena 1", "Enter BARABAS."])
      stage = Enum.find(pieces, &(&1.text == "Enter BARABAS."))

      assert pieces |> TextFromWord.review(stage.id, []) |> TextFromWord.premarked() =~
               "\n{AC}Enter BARABAS."
    end

    test "is read back by the import as it reads the text itself" do
      {:ok, paragraphs} = WordLayout.paragraphs("test/fixtures/word_files/ejercicio.docx")

      for text <- [
            Enum.map_join(paragraphs, "\n", &TextFromWord.text/1),
            Enum.join(@every_kind, "\n"),
            "{e}Escena 1\n{p}FEBO {ap}(Aparte) {pr}(((Baptisé ! Que résoudre ?)))"
          ] do
        again = text |> WordParser.paragraphs_from_text() |> tagged() |> TextFromWord.premarked()
        assert draft(again) == draft(text)
      end
    end

    test "words said aside in parentheses of their own are an aside, as the import reads them" do
      assert [_scene, _speaker, %{kind: :pr, aside: true, text: "(Baptisé !)"}] =
               tagged(["{e}Escena 1", "{p}FEBO {pr}(((Baptisé !)))"])
    end

    test "keeps its blank lines, so every line keeps its number" do
      assert ["", "{E}Escena 1", "", "{P}FEBO {V}Uno."] ==
               tagged(["", "{e}Escena 1", "", "{p}FEBO {v}Uno."])
               |> TextFromWord.premarked()
               |> String.split("\n")
    end

    test "is told from an unmarked one by its tags" do
      assert TextFromWord.format(Enum.map(@scene, &paragraph/1)) == {:unmarked, 0}

      assert TextFromWord.format(WordLayout.paragraphs_from_text("{e}Uno\n{p}FEBO {V}Dos.")) ==
               {:premarked, 3}
    end
  end

  test "the summary tells an aside corrected from its kind" do
    pieces = propose(@scene)
    verse = Enum.find(pieces, &(&1.text == "Go tell 'em the Jew of Malta sent thee, man;"))

    assert %{corrections: [%{from: "v", to: "v aside", doubted: false}]} =
             pieces |> TextFromWord.review(verse.id, aside: true) |> TextFromWord.summary()
  end

  test "a .docx is read with the layout its reader sees: italics, tabs, indents, centring" do
    path =
      docx_body("""
      <w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:rPr><w:i/></w:rPr><w:t>Entre Valérie.</w:t></w:r></w:p>
      <w:p><w:pPr><w:ind w:left="1416" w:firstLine="708"/></w:pPr><w:r><w:t>BARABAS</w:t></w:r><w:r><w:tab/><w:t xml:space="preserve">(aside) </w:t></w:r><w:r><w:rPr><w:i w:val="0"/></w:rPr><w:t>So.</w:t></w:r></w:p>
      """)

    assert WordLayout.paragraphs(path) ==
             {:ok,
              [
                %{
                  runs: [%{text: "Entre Valérie.", italic: true}],
                  indent: 0,
                  first_line: 0,
                  align: "center"
                },
                %{
                  runs: [%{text: "BARABAS\t(aside) So.", italic: false}],
                  indent: 1416,
                  first_line: 708,
                  align: nil
                }
              ]}
  end
end
