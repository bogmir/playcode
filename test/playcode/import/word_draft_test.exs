defmodule Playcode.Import.WordDraftTest do
  @moduledoc """
  The draft of a premarked text, `WordParser.draft/2`: the play as the Word import would
  store it, built in memory for Text from Word's preview. The import inserts exactly
  these rows, so the draft is compared with what the import then stored.
  """
  use Playcode.DataCase, async: true

  import Playcode.TestFixtures

  import Playcode.ImportHelpers,
    only: [export_tei: 1, in_order?: 2, xml_elements: 2, xml_texts: 2, xml_texts: 3]

  alias Playcode.{Catalogue, Outline, PlayContent}
  alias Playcode.Catalogue.Paratext
  alias Playcode.Import.WordParser
  alias Playcode.PlayContent.Element

  @ejercicio "test/fixtures/word_files/ejercicio.docx"
  @bartholomew "test/fixtures/word_files/bartholomew_fair.docx"

  defp play_with_paratexts(play), do: Catalogue.get_play_with_all!(play.id)

  defp file_paragraphs(path) do
    {:ok, paragraphs} = WordParser.paragraphs(path)
    paragraphs
  end

  defp draft!(paragraphs, play) do
    assert {:ok, draft} = WordParser.draft(paragraphs, play_with_paratexts(play))
    draft
  end

  defp assert_draft_is_stored(paragraphs, play \\ play_fixture()) do
    draft = draft!(paragraphs, play)
    assert {:ok, _} = WordParser.import_content(play.id, paragraphs)

    assert_same(rows(draft.divisions), rows(PlayContent.load_play_content(play.id)))
    assert outline(draft.paratexts, draft.divisions) == stored_outline(play)
    draft
  end

  # Row by row, so that a long play's difference prints as its first differing row.
  defp assert_same(drafted, stored) do
    mismatch = drafted |> Enum.zip(stored) |> Enum.find(fn {a, b} -> a != b end)
    if mismatch, do: assert(elem(mismatch, 0) == elem(mismatch, 1))
    assert length(drafted) == length(stored)
  end

  defp rows(divisions) do
    Enum.flat_map(divisions, fn division ->
      {type, title, number, position, entries, _children, _elements} = division(division)

      [{type, title, number, position, entries}] ++
        Enum.flat_map(division.loaded_elements, &element_rows/1) ++
        rows(children(division))
    end)
  end

  defp element_rows(element) do
    {type, content, n, part, label, aside, continues, position, speakers, _children} =
      element(element)

    [{type, content, n, part, label, aside, continues, position, speakers}] ++
      Enum.flat_map(children(element), &element_rows/1)
  end

  defp tree(divisions), do: Enum.map(divisions, &division/1)

  defp division(division) do
    {division.type, division.title, division.number, division.position, entries(division),
     tree(children(division)), Enum.map(division.loaded_elements, &element/1)}
  end

  defp children(%{children: children}) when is_list(children), do: children
  defp children(_division), do: []

  defp entries(%{entries: entries}) when is_list(entries),
    do: Enum.map(entries, &{&1.name, &1.position, &1.character.xml_id, &1.character.name})

  defp entries(_division), do: []

  defp element(element) do
    {element.type, element.content, element.line_number, element.part, element.speaker_label,
     element.is_aside, element.aside_continues, element.position,
     Enum.map(element.element_characters, & &1.character.name),
     Enum.map(children(element), &element/1)}
  end

  # Items at one position fall in id order, and the draft's ids are not the stored ones.
  defp outline(paratexts, divisions) do
    paratexts
    |> Outline.items(divisions)
    |> Enum.map(fn
      %Paratext{} = p -> {p.position, :paratext, p.kind, p.heading, p.content, p.origin}
      division -> {division.position, :division, division.type, division.title}
    end)
    |> Enum.sort()
  end

  defp stored_outline(play) do
    play = play_with_paratexts(play)
    outline(play.paratexts, PlayContent.load_play_content(play.id))
  end

  describe "the draft is what the import stores" do
    test "for the exercise" do
      assert_draft_is_stored(file_paragraphs(@ejercicio))
    end

    test "for Bartholomew Fair, prologue, induction and all" do
      assert_draft_is_stored(file_paragraphs(@bartholomew))
    end

    test "for speeches with no act or scene before them" do
      draft = assert_draft_is_stored(["{p}FEBO {v}Uno.", "{p}RICARDO {v}Dos."])
      assert [_cast_list, _act] = draft.divisions
    end

    test "for a prologue holding a stanza, then an act" do
      assert_draft_is_stored([
        "PROLOGUE",
        "{p}PROLOGUE {m} {v}First line,",
        "{v}second line.",
        "ACTO PRIMERO",
        "{e}Escena 1",
        "{p}FEBO {pr}Prosa.",
        "{p}RICARDO {ap}(Aparte) {v}Un aparte."
      ])
    end

    test "numbered by the play's own rule" do
      play = play_fixture()

      {:ok, play} =
        Catalogue.update_play(play, %{numbering_type: "VP", numbering_restart: "scene"})

      paragraphs = [
        "{e}Escena 1",
        "{p}FEBO {v}Uno.",
        "{pr}Prosa.",
        "{e}Escena 2",
        "{p}RICARDO {v}Dos."
      ]

      draft = draft!(paragraphs, play)
      assert {:ok, _} = WordParser.import_content(play.id, paragraphs)

      assert tree(draft.divisions) == tree(PlayContent.load_play_content(play.id))
    end
  end

  test "a re-import keeps the paratexts typed by hand, and the draft prints them" do
    play = play_fixture()

    assert {:ok, _} =
             WordParser.import_content(play.id, [
               "Old front matter.",
               "{e}Escena 1",
               "{p}FEBO {v}Uno."
             ])

    {:ok, manual} =
      Catalogue.create_paratext(%{
        play_id: play.id,
        kind: "dedicatoria",
        heading: "Dedicatoria",
        content: "Al lector.",
        position: 5,
        origin: "manual"
      })

    paragraphs = ["New front matter.", "{e}Escena 1", "{p}FEBO {v}Dos."]
    draft = draft!(paragraphs, play)

    contents = Enum.map(draft.paratexts, & &1.content)
    assert "New front matter." in contents
    assert "Al lector." in contents
    refute "Old front matter." in contents
    assert manual in draft.paratexts

    assert {:ok, _} = WordParser.import_content(play.id, paragraphs)
    assert outline(draft.paratexts, draft.divisions) == stored_outline(play)
  end

  test "the summary counts acts, scenes, verses and each speaker's speeches" do
    play = play_fixture()
    paragraphs = file_paragraphs(@ejercicio)
    draft = draft!(paragraphs, play)
    assert {:ok, _} = WordParser.import_content(play.id, paragraphs)

    assert %{acts: 1, scenes: 1} = draft.summary
    assert draft.summary.verses == Catalogue.get_play!(play.id).verse_count
    assert [{"RICARDO", ricardo} | _] = draft.summary.speakers
    assert ricardo > 1
  end

  # A name in brackets is one the editor supplied: TEI writes <sp who="#MIR"><speaker>[MIRTIL]
  # </speaker>, the character's own speech under the label as printed.
  test "a speaker's name in brackets is the same character, printed as written" do
    play = play_fixture()
    paragraphs = ["{e}Scène 1", "{p}MÉNON {v}Un.", "{p}[MÉNON] {v}Deux."]
    draft = draft!(paragraphs, play)
    assert {:ok, _} = WordParser.import_content(play.id, paragraphs)

    assert draft.summary.speakers == [{"MÉNON", 2}]
    assert [%{name: "MÉNON", xml_id: "menon"}] = PlayContent.list_characters(play.id)

    [_cast_list, act] = PlayContent.load_play_content(play.id)
    [scene] = act.children

    assert Enum.map(scene.loaded_elements, &{&1.speaker_label, hd(Element.characters(&1)).name}) ==
             [
               {"MÉNON", "MÉNON"},
               {"[MÉNON]", "MÉNON"}
             ]
  end

  # 39,543 of the corpus's 257,231 <speaker> labels end in a period: edition text, kept.
  test "a speaker's name with and without a trailing period is one character" do
    play = play_fixture()

    assert {:ok, _} =
             WordParser.import_content(play.id, [
               "{e}Scène 1",
               "{p}L'INFANTE. {v}Un.",
               "{p}L'INFANTE {v}Deux."
             ])

    xml = export_tei(play)

    assert xml_texts(xml, "role") == ["L'INFANTE"]
    assert xml_texts(xml, "speaker") == ["L'INFANTE.", "L'INFANTE"]

    assert xml |> xml_elements("sp") |> Enum.map(&elem(&1, 0)["who"]) == [
             "#l_infante",
             "#l_infante"
           ]
  end

  test "the summary counts a speaker's speeches under one name, whatever the case typed" do
    draft =
      draft!(
        ["{e}Escena 1", "{p}FEBO {v}Uno.", "{p}Febo {v}Dos.", "{p}ANA {v}Tres."],
        play_fixture()
      )

    assert draft.summary.speakers == [{"FEBO", 2}, {"ANA", 1}]
  end

  test "the summary's acts leave out the prologue, the induction and the epilogue" do
    draft = draft!(file_paragraphs(@bartholomew), play_fixture())
    assert %{acts: 5, scenes: 30} = draft.summary
  end

  # A row's id comes from its play and its paragraph's place, not from its text. The
  # premarked page, which sent only the rows an edit changed, relied on it; no page does now.
  test "an edit to one paragraph leaves the other rows' ids as they were" do
    play = play_fixture()
    paragraphs = file_paragraphs(@ejercicio)
    edited = List.update_at(paragraphs, 20, &(&1 <> " x"))

    ids = fn draft -> draft.lines |> Map.keys() |> MapSet.new() end
    first = draft!(paragraphs, play)

    assert ids.(draft!(paragraphs, play)) == ids.(first)
    assert MapSet.size(MapSet.difference(ids.(first), ids.(draft!(edited, play)))) == 0

    assert Enum.map(first.paratexts, & &1.id) ==
             Enum.map(draft!(paragraphs, play).paratexts, & &1.id)
  end

  test "the same text imported twice is stored again, under the same ids" do
    play = play_fixture()
    paragraphs = file_paragraphs(@ejercicio)

    assert {:ok, _} = WordParser.import_content(play.id, paragraphs)
    assert {:ok, _} = WordParser.import_content(play.id, paragraphs)

    assert_same(
      rows(draft!(paragraphs, play).divisions),
      rows(PlayContent.load_play_content(play.id))
    )
  end

  test "two plays drafted from one text share no id" do
    paragraphs = file_paragraphs(@ejercicio)
    a = draft!(paragraphs, play_fixture()).lines |> Map.keys() |> MapSet.new()
    b = draft!(paragraphs, play_fixture()).lines |> Map.keys() |> MapSet.new()
    assert MapSet.disjoint?(a, b)
  end

  test "every row knows the paragraph it came from" do
    play = play_fixture()
    draft = draft!(["{e}Escena 1", "", "{p}FEBO {v}Uno.", "{v}Dos."], play)

    [_cast_list, act] = draft.divisions
    [scene] = act.children
    [speech] = scene.loaded_elements
    [uno, dos] = speech.children

    assert draft.lines[scene.id] == 0
    assert draft.lines[speech.id] == 2
    assert draft.lines[uno.id] == 2
    assert draft.lines[dos.id] == 3
  end

  # What the text became is read from the play's TEI, once the draft is known to be what
  # the import stored.
  describe "what the import mends" do
    defp mended(paragraphs) do
      play = play_fixture()
      draft = assert_draft_is_stored(paragraphs, play)
      {export_tei(play), Enum.map(draft.warnings, &{&1.line, &1.kind})}
    end

    defp speeches(xml), do: xml_texts(xml, "sp")

    # Each aside's words and its place in its aside: seg1 opens one, seg2 goes on with it.
    defp asides(xml) do
      for {attrs, words} <- xml_elements(xml, "seg"),
          do: {words, attrs["xml:id"] |> String.split("-") |> List.last()}
    end

    test "an untagged paragraph after prose in a speech is the rest of that prose" do
      {xml, warnings} = mended(["{e}Escena 1", "{p}FEBO {pr}Uno, que", "llega tarde.", "más."])

      assert xml_texts(xml, "p", within: "sp") == ["Uno, que llega tarde. más."]
      assert warnings == []
    end

    test "an untagged act heading after prose opens its act" do
      {xml, _warnings} =
        mended([
          "JORNADA PRIMERA",
          "{e}Escena 1",
          "{p}JUAN {pr}Hablo en prosa.",
          "JORNADA SEGUNDA",
          "{e}Escena 1",
          "{p}PEDRO {pr}Y yo."
        ])

      assert xml_texts(xml, "head", within: "body") ==
               ["JORNADA PRIMERA", "Escena 1", "JORNADA SEGUNDA", "Escena 1"]
    end

    test "an aside cut by such a paragraph break closes" do
      assert {_xml, []} =
               mended(["{e}Escena 1", "{p}FEBO {pr}Hola ((aparte que", "sigue)) y fin."])
    end

    test "a speaker's name under another tag, before the speech's own, is the speaker" do
      {xml, warnings} =
        mended([
          "{e}Escena 1",
          "{p}MOONCALF {pr}Uno.",
          "{pr} MOONCALF {pr}Dos.",
          "{R} MOONCALF {v}Tres."
        ])

      assert speeches(xml) == ["MOONCALF Uno.", "MOONCALF Dos.", "MOONCALF Tres."]
      assert warnings == []
    end

    test "a speaker's name under another tag is the speaker, a trailing period or not" do
      {xml, warnings} =
        mended(["{e}Scène 1", "{p}L'INFANTE. {pr}Un.", "{pr} L'INFANTE {pr}Deux."])

      assert speeches(xml) == ["L'INFANTE. Un.", "L'INFANTE. Deux."]
      assert warnings == []
    end

    test "a tag with spaces inside its braces, and a speaker's name in braces" do
      {xml, warnings} = mended(["{e}Escena 1", "{p}COKES {PR }Uno.", "{p} {COKES}{pr}Dos."])

      assert speeches(xml) == ["COKES Uno.", "COKES Dos."]
      assert warnings == []
    end

    test "an aside a paragraph break cuts is one aside, across a stage direction too" do
      {xml, warnings} =
        mended([
          "{e}Escena 1",
          "{p}FEBO {pr}Hola ((aparte",
          "{pr}que sigue)) y fin.",
          "{p}WASP {pr}((Uno.",
          "{ac}Se mueve.))",
          "{p}BRISTLE {pr}Dos."
        ])

      assert warnings == []
      assert asides(xml) == [{"aparte", "seg1"}, {"que sigue", "seg2"}, {"Uno.", "seg1"}]

      assert xml_texts(xml, "p", within: "sp") ==
               ["Hola aparte", "que sigue y fin.", "Uno.", "Dos."]

      assert "Se mueve." in xml_texts(xml, "stage")
    end

    # As the TEI import reads a last scene holding only closing words (tei_roundtrip_test).
    test "closing words that end an act are its trailer, tagged {e} or not" do
      {xml, warnings} =
        mended([
          "{a}Acto I",
          "{e}Escena 1",
          "{p}FEBO {pr}Uno.",
          "{e}FIN DEL PRIMER ACTO",
          "{a}Acto II",
          "{e}Escena 1",
          "{p}FEBO {pr}Dos.",
          "FIN."
        ])

      assert warnings == []
      assert xml_texts(xml, "trailer") == ["FIN DEL PRIMER ACTO", "FIN."]
      assert in_order?(xml, ["Acto I", "FIN DEL PRIMER ACTO", "Acto II", "FIN."])
    end

    test "closing words with more of the act after them close nothing" do
      {xml, _warnings} =
        mended([
          "{e}FIN DE LA PRIMERA PARTE",
          "{e}Escena 2",
          "{p}FEBO {pr}Uno, ya",
          "fine words."
        ])

      assert xml_texts(xml, "p", within: "sp") == ["Uno, ya fine words."]
      assert xml_texts(xml, "trailer") == []
    end

    test "what cannot be told apart stays as typed, and warned" do
      assert {_xml, [{2, :untagged}]} = mended(["{e}Escena 1", "{p}FEBO {v}Uno,", "dos."])

      assert {_xml, [{3, :untagged}]} =
               mended(["{e}Escena 1", "{p}FEBO {pr}Uno.", "{ac}Vase.", "Nota."])

      assert {_xml, [{1, :untagged}]} = mended(["{e}Escena 1", "JOHN LITTLEWIT a proctor"])
    end
  end

  describe "what can be read more than one way" do
    test "an untagged paragraph after prose that reads as something else is not joined to it" do
      for other <- ["LAURA", "(Vase.)", "ESCENA II", "FIN DEL PRIMER ACTO"] do
        {xml, warnings} =
          mended(["{e}Escena 1", "{p}FEBO {pr}Uno.", other, "{p}LAURA {pr}Tres."])

        assert xml_texts(xml, "p", within: "sp") == ["Uno.", "Tres."], other
        assert xml_texts(xml, "speaker") == ["FEBO", "LAURA"], other
        assert warnings == [{2, :untagged}], other
      end
    end

    test "an aside around words in parentheses keeps them whole" do
      {xml, []} =
        mended(["{e}Scène 1", "{p}BARABAS {ap}(À part) {pr}(((Baptisé ! Que résoudre ?)))"])

      assert [{%{"type" => "delivery"}, "(À part)"}] = xml_elements(xml, "stage")
      assert xml_texts(xml, "seg") == ["(Baptisé ! Que résoudre ?)"]
      assert xml_texts(xml, "p", within: "sp") == ["(À part) (Baptisé ! Que résoudre ?)"]

      {xml, []} = mended(["{e}Escena 1", "{p}FEBO {v}((a)) b ((c))"])

      assert xml_texts(xml, "seg") == ["a", "c"]
      assert xml_texts(xml, "l") == ["a b c"]
    end

    test "a speaker's name typed in another case is the same speaker" do
      paragraphs = ["{e}Escena 1", "{p}FEBO {v}Uno.", "{pr}Febo {v}Dos."]
      {xml, warnings} = mended(paragraphs)

      assert speeches(xml) == ["FEBO Uno.", "FEBO Dos."]
      assert warnings == []
      assert draft!(paragraphs, play_fixture()).summary.speakers == [{"FEBO", 2}]
    end

    test "a speaker tag with no name makes no speaker of what follows" do
      {xml, _warnings} =
        mended([
          "{e}Escena 1",
          "{p}FEBO {v}Uno.",
          "{p} {v}Sin nombre.",
          "{ap}{v}Un aparte."
        ])

      assert speeches(xml) == ["FEBO Uno.", "Sin nombre. Un aparte."]
      assert xml_texts(xml, "speaker") == ["FEBO"]
      assert asides(xml) == [{"Un aparte.", "seg1"}]
    end

    test "a closing with more of the act after it is no scene" do
      draft =
        assert_draft_is_stored([
          "{a}ACT V",
          "{e}Scene 1",
          "{p}KING {v}Farewell.",
          "{ac}[Exeunt.]",
          "{e}THE END",
          "Printed at London by I. Okes, 1640."
        ])

      assert draft.summary.scenes == 1

      assert Enum.map(draft.warnings, &{&1.line, &1.kind}) ==
               [{4, :closing_inside_act}, {5, :untagged}]
    end

    test "words said aside inside typed italics" do
      {xml, []} = mended(["{e}Escena 1", "{p}FEBO {v}<<Hola ((adiós)) fin>>"])

      assert xml_texts(xml, "emph") == ["Hola", "adiós", "fin"]
      assert xml_texts(xml, "emph", within: "seg") == ["adiós"]
      assert xml_texts(xml, "seg", within: "emph") == []

      {xml, []} = mended(["{e}Escena 1", "{p}FEBO {v}Hola <<((adiós))>> fin"])

      assert xml_texts(xml, "emph", within: "seg") == ["adiós"]
      assert xml_texts(xml, "l") == ["Hola adiós fin"]
    end

    test "an aside a break cuts does not run on past the words after its close" do
      {xml, _warnings} =
        mended([
          "{e}Escena 1",
          "{p}FEBO {v}Uno ((dos",
          "{v}tres)) cuatro",
          "{ap}{v}cinco"
        ])

      assert asides(xml) == [{"dos", "seg1"}, {"tres", "seg2"}, {"cinco", "seg1"}]
      assert xml_texts(xml, "l") == ["Uno dos", "tres cuatro", "cinco"]
    end

    test "a number typed at a line's start is stored with it" do
      assert_draft_is_stored([
        "{e}Escena 1",
        ~s({ac}<lb n="3"/>Vase.),
        ~s({p}FEBO {v}<lb n="5"/>Uno.)
      ])
    end
  end

  describe "warnings" do
    defp warnings(paragraphs) do
      draft = draft!(paragraphs, play_fixture())
      Enum.map(draft.warnings, &{&1.line, &1.kind})
    end

    test "an untagged paragraph after the text starts" do
      assert warnings(["{e}Escena 1", "{p}FEBO {v}Uno.", "OBSERVACIONES:"]) == [{2, :untagged}]
    end

    test "a speaker's name tagged as words, whatever the numbering" do
      for type <- ~w(V VP VL S) do
        draft =
          draft!(
            ["{e}Escena 1", "{p}FEBO {v}Uno.", "{pr} FEBO", "{v}¡Qué pronto!"],
            play_fixture(%{"numbering_type" => type})
          )

        assert Enum.map(draft.warnings, &{&1.line, &1.kind}) == [{2, :speaker_as_words}], type
      end
    end

    test "text before the first tag of a play with no heading" do
      assert warnings(["Texto suelto antes", "{p}FEBO {v}Uno."]) == [{0, :untagged}]
    end

    test "a tag the parser does not know, left as typed" do
      assert warnings(["{e}Escena 1", "{R}Vase."]) == [{1, :unknown_tag}]
    end

    test "text before the paragraph's first tag" do
      assert warnings(["{e}Escena 1", "Nota {p}FEBO {v}Uno."]) == [{1, :dropped_text}]
    end

    test "a middle or final part with no initial part open" do
      assert warnings(["{e}Escena 1", "{p}FEBO {v}Uno.", "{p}RICARDO {tf}¿No lo ves?"]) ==
               [{2, :part_without_initial}]
    end

    test "an initial part no final part closes" do
      assert warnings(["{e}Escena 1", "{p}FEBO {ti}¿Cantan?", "{p}RICARDO {v}Dos."]) ==
               [{1, :initial_unfinished}]

      assert warnings(["{e}Escena 1", "{p}FEBO {v}Uno.", "{ti}pues ¿qué te aflige?"]) ==
               [{2, :initial_unfinished}]
    end

    test "a split verse may cross a scene, not an act" do
      assert warnings([
               "{a}Acte I",
               "{e}Scène 2",
               "{p}CTÉSIPHONTE {ti}Alors… mais le Roi vient.",
               "{e}Scène 3",
               "{p}SOSARME {tf}Ah dieux ! Il n'est pas mort,"
             ]) == []

      assert warnings([
               "{a}Acte I",
               "{e}Scène 1",
               "{p}CTÉSIPHONTE {ti}Alors… mais le Roi vient.",
               "{a}Acte II",
               "{e}Scène 1",
               "{p}SOSARME {tf}Ah dieux ! Il n'est pas mort,"
             ]) == [{2, :initial_unfinished}, {5, :part_without_initial}]
    end

    # As the TEI import keeps a heading-only scene ("ACTO 2", "SCENA MUTA").
    test "a scene with nothing but its heading, kept with it" do
      paragraphs = ["{e}PRIMERA PARTE", "{e}Escena 2", "{p}FEBO {pr}Uno."]
      draft = assert_draft_is_stored(paragraphs)

      assert for(d <- draft.divisions, c <- d.children, do: c.title) ==
               ["PRIMERA PARTE", "Escena 2"]

      assert warnings(paragraphs) == [{0, :empty_scene}]
    end

    # A name followed by the speech's own tag is read as the speaker ("what the import
    # mends"); one standing alone is left as typed.
    test "a speaker's name tagged as words" do
      assert warnings(["{e}Escena 1", "{p}FEBO {v}Uno.", "{pr} FEBO", "{v}¡Qué pronto!"]) ==
               [{2, :speaker_as_words}]
    end

    test "an aside opened and never closed" do
      assert warnings(["{e}Escena 1", "{p}FEBO {pr}Hola ((aparte sin cerrar"]) ==
               [{1, :unclosed_aside}]
    end

    test "an aside's (( or )) the line's tags part from its pair" do
      assert warnings(["{e}Escena 1", "{p}FEBO {ti}Uno ((¡ay! {ac}(Suspira) {tf}qué pena)) fin"]) ==
               [{1, :unpaired_aside}]

      assert warnings(["{e}Escena 1", "{p}FEBO {v}Uno)) dos"]) == [{1, :unpaired_aside}]
    end

    test "an aside closed inside the stage direction that splits its verse" do
      draft =
        draft!(["{e}Escena 1", "{p}FEBO {v}Uno ((¡ay! {ac}Suspira)) {v}fin"], play_fixture())

      assert draft.errors == []
      assert Enum.map(draft.warnings, &{&1.line, &1.kind}) == [{1, :unpaired_aside}]
    end

    test "each warning keeps the text it is about" do
      draft = draft!(["{e}Escena 1", "{R}Vase."], play_fixture())
      assert [%{text: "{R}Vase."}] = draft.warnings
    end

    test "the exercise has none" do
      assert warnings(file_paragraphs(@ejercicio)) == []
    end

    # The fixture stops before the exercise's closing notes; these are its lines.
    test "the exercise's closing notes are untagged lines" do
      notes = [
        "OBSERVACIONES: ",
        "No se marca \"JORNADA I\" o \"ACTO I\".",
        "No hay que dejar líneas en blanco. ",
        "Acotación \"Vase\" al final de una línea se reubica en una nueva línea separada.",
        "Acotación dentro de un parlamento: se reubica en una nueva línea, y se marca también el texto del diálogo que sigue a la acotación"
      ]

      paragraphs = file_paragraphs(@ejercicio) ++ ["", ""] ++ notes
      first = length(paragraphs) - 5

      assert warnings(paragraphs) == for(line <- first..(first + 4), do: {line, :untagged})
    end

    test "Bartholomew Fair: its names tagged as prose, its untagged paragraphs and its {R}" do
      counts =
        @bartholomew |> file_paragraphs() |> warnings() |> Enum.frequencies_by(&elem(&1, 1))

      # Its 28 names tagged as prose, its {R}, its 31 prose paragraphs carried over untagged
      # and the asides they split are mended ("what the import mends"); left are the 38 lines
      # of the cast list, which premarking has no tag for; its {e}THE END is the last act's
      # trailer.
      assert counts == %{untagged: 38}
    end
  end

  test "a line with markup the database refuses is an error, and the import refuses the text" do
    play = play_fixture()
    assert {:ok, _} = WordParser.import_content(play.id, ["{e}Escena 1", "{p}FEBO {v}Antes."])
    before = PlayContent.load_play_content(play.id) |> rows()

    paragraphs = ["{e}Escena 1", "{p}FEBO {v}Uno <stage>dos."]
    draft = draft!(paragraphs, play)

    assert [%{line: 1, kind: :refused, text: "{p}FEBO {v}Uno <stage>dos."}] = draft.errors
    assert {:error, {:refused, [%{line: 1}]}} = WordParser.import_content(play.id, paragraphs)
    assert rows(PlayContent.load_play_content(play.id)) == before
  end

  test "a text with no row in it is not imported" do
    play = play_fixture()

    assert [%{line: 0, kind: :no_text}] = draft!(["Hello"], play).errors
    assert {:error, {:refused, _errors}} = WordParser.import_content(play.id, ["Hello"])
  end

  test "a speaker's name the database cannot hold is refused, not crashed on" do
    play = play_fixture()
    long = "{p}FEBO " <> String.duplicate("Señora, ", 42)

    for paragraphs <- [["{e}Escena 1", long], ["{e}Escena 1", "{p}[ ] {v}Uno."]] do
      assert [%{line: 1, kind: :refused}] = draft!(paragraphs, play).errors

      assert {:error, {:refused, [%{line: 1}]}} =
               WordParser.import_content(play.id, paragraphs)
    end
  end

  test "an editor's bracketed name is the name inside, and only a whole one" do
    draft =
      draft!(["{e}Escena 1", "{p}[FEBO] {v}Uno.", "{p}[FEBO] y [LAURA] {v}Dos."], play_fixture())

    assert [cast_list | _] = draft.divisions
    assert Enum.map(cast_list.entries, & &1.name) == ["FEBO", "[FEBO] y [LAURA]"]
  end

  test "a clean text has no errors" do
    assert draft!(file_paragraphs(@ejercicio), play_fixture()).errors == []
  end
end
