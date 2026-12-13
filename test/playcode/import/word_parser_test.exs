defmodule Playcode.Import.WordParserTest do
  @moduledoc """
  The "premarcado" Word importer, driven the way the play detail page drives it:
  `WordParser.import_content/2` on a .docx, then read back as the play's TEI.
  Each paragraph of the document is one string in these tests. The upload
  itself, and the text the export does not carry, are asserted in
  test/playcode_web/live/admin/play_detail_live_test.exs.
  """
  use Playcode.DataCase, async: true

  import Playcode.ImportHelpers
  import Playcode.TestFixtures

  alias Playcode.Import.WordParser

  defp import_word(paragraphs, play \\ play_fixture()) do
    assert {:ok, _} = WordParser.import_content(play.id, docx(paragraphs))
    export_tei(play)
  end

  defp speeches(xml) do
    xml
    |> xml_elements("sp")
    |> Enum.map(fn {_attrs, text} -> text end)
  end

  describe "a file that is not a premarcado document" do
    test "is refused, whether missing or not a .docx" do
      play = play_fixture()

      assert {:error, _} = WordParser.import_content(play.id, "/nonexistent/file.docx")
      assert {:error, _} = WordParser.import_content(play.id, write_tmp!("not a zip", ".docx"))
    end
  end

  describe "pasted text" do
    test "imports as the .docx it was copied from" do
      path = "test/fixtures/word_files/ejercicio.docx"
      {:ok, paragraphs} = WordParser.paragraphs(path)
      pasted = paragraphs |> Enum.join("\n") |> WordParser.paragraphs_from_text()

      from_text = play_fixture()
      from_docx = play_fixture()
      assert {:ok, _} = WordParser.import_content(from_text.id, pasted)
      assert {:ok, _} = WordParser.import_content(from_docx.id, path)

      text_xml = export_tei(from_text)
      docx_xml = export_tei(from_docx)
      assert speeches(text_xml) == speeches(docx_xml)
      assert xml_texts(text_xml, "l") == xml_texts(docx_xml, "l")
      assert speeches(text_xml) != []
    end

    test "reads Windows line endings and keeps blank lines as empty paragraphs" do
      paragraphs = WordParser.paragraphs_from_text("{e}Escena 1\r\n\r\n{p}FEBO {v}Uno.\r\n")

      assert paragraphs == ["{e}Escena 1", "", "{p}FEBO {v}Uno.", ""]

      play = play_fixture()
      assert {:ok, _} = WordParser.import_content(play.id, paragraphs)
      assert xml_texts(export_tei(play), "l") == ["Uno."]
    end
  end

  describe "a stage direction on its own line inside a speech" do
    test "is the speech's, when the speech goes on after it" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}FEBO {pr}Uno.",
          "{ac}[To Mooncalf]",
          "{pr}Dos.",
          "{ac}[Enter WHIT.]",
          "{ac}[Aside]",
          "{v}Tres."
        ])

      assert speeches(xml) == ["FEBO Uno. [To Mooncalf] Dos. [Enter WHIT.] [Aside] Tres."]

      assert xml_texts(xml, "stage", within: "sp") == [
               "[To Mooncalf]",
               "[Enter WHIT.]",
               "[Aside]"
             ]
    end

    test "is the same in a prologue, which has no scenes" do
      xml = import_word(["PROLOGUE", "{p}PROLOGUE {pr}Uno.", "{ac}[Bows]", "{pr}Dos."])

      assert speeches(xml) == ["PROLOGUE Uno. [Bows] Dos."]
    end

    test "stays between the speeches when the next line starts a new one" do
      xml = import_word(["{e}Escena 1", "{p}FEBO {v}Uno.", "{ac}Vase.", "{p}RICARDO {v}Dos."])

      assert speeches(xml) == ["FEBO Uno.", "RICARDO Dos."]
      assert xml_texts(xml, "stage", within: "sp") == []
      assert xml_texts(xml, "stage") == ["Vase."]
    end
  end

  describe "the tags" do
    test "speaker, verse, prose and stage direction, in any case" do
      xml =
        import_word([
          "{e}Escena 1",
          "{ac}Sale el Rey.",
          "{p}FEBO  {v}Será remedio casarte.",
          "{v}pon a esta puerta el oído.",
          "{P}JOHN {PR} To be or not to be.",
          "{p}DUKE {ac}Aparte. {v}My lord.",
          "{AC}Vanse."
        ])

      assert xml_texts(xml, "speaker") == ["FEBO", "JOHN", "DUKE"]

      assert xml_texts(xml, "l") == [
               "Será remedio casarte.",
               "pon a esta puerta el oído.",
               "My lord."
             ]

      assert xml_texts(xml, "p", within: "sp") == ["To be or not to be."]
      assert xml_texts(xml, "stage") == ["Sale el Rey.", "Aparte.", "Vanse."]
      assert xml_texts(xml, "stage", within: "sp") == ["Aparte."]
    end

    test "a stage direction between two pieces of one verse or paragraph stays inside it" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}FEBO  {v}Éste dice: {ac}(Lea) {v}«Señor, yo soy Estacio,",
          "{v}pon a esta puerta el oído.",
          "{p}JOHN {pr}To be {ac}[Aside.] {pr}or not {ac}[Sighs.] {pr}to be.",
          "{p}DUKE {ac}Aparte. {v}My lord. {ac}Vase.",
          "{p}ANA {ti}Hasta {ac}(Vase.) {tf}luego."
        ])

      assert xml_texts(xml, "l") == [
               "Éste dice: (Lea) «Señor, yo soy Estacio,",
               "pon a esta puerta el oído.",
               "My lord.",
               "Hasta",
               "luego."
             ]

      assert xml_texts(xml, "p", within: "sp") == ["To be [Aside.] or not [Sighs.] to be."]
      assert xml_texts(xml, "stage", within: "l") == ["(Lea)"]
      assert xml_texts(xml, "stage", within: "p") == ["[Aside.]", "[Sighs.]"]

      assert xml_texts(xml, "stage", within: "sp") -- ["(Lea)", "[Aside.]", "[Sighs.]"] ==
               ["Aparte.", "Vase.", "(Vase.)"]
    end

    test "a verse split between speakers keeps its parts" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}DUQUE  {ti}¿Cantan?",
          "{p}RICARDO  {tm}¿No lo ves?",
          "{p}DUQUE  {tf}¿Pues quién"
        ])

      assert Enum.map(xml_elements(xml, "l"), fn {attrs, _} -> attrs["part"] end) ==
               ["I", "M", "F"]
    end

    # As the files do: a split verse is one verse, numbered on its first part, and each
    # part keeps an identifier of its own.
    test "a split verse takes one number, on its first part" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}DUQUE  {ti}¿Cantan?",
          "{p}RICARDO  {tm}¿No lo ves?",
          "{p}DUQUE  {tf}¿Pues quién",
          "{v}será sino Laura?"
        ])

      lines = Enum.map(xml_elements(xml, "l"), fn {attrs, _} -> attrs end)

      assert Enum.map(lines, & &1["n"]) == ["1", nil, nil, "2"]

      assert lines
             |> Enum.map(& &1["xml:id"])
             |> Enum.uniq()
             |> Enum.reject(&is_nil/1)
             |> length() == 4
    end

    # {m} used to create an empty line group and then drop every verse after it.
    test "{m} opens a new stanza that holds the verses after it" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}FEBO  {v}uno",
          "{v}dos",
          "{m}",
          "{v}tres",
          "{v}cuatro",
          "{p}ANA  {v}cinco",
          "{m}",
          "{v}seis"
        ])

      assert xml_texts(xml, "l") == ~w(uno dos tres cuatro cinco seis)
      assert xml_texts(xml, "lg") == ["tres cuatro", "seis"]
      assert speeches(xml) == ["FEBO uno dos tres cuatro", "ANA cinco seis"]
    end

    test "{m} with no speaker open still keeps its verses" do
      xml = import_word(["{e}Escena 1", "{m}", "{v}sin hablante", "{v}todavía"])

      assert xml_texts(xml, "l", within: "lg") == ["sin hablante", "todavía"]
    end

    # FileMaker's premarking writes {M} on the verse that opens a stanza ("{M}Pour te dire
    # ce qui m'en semble," in EMOTHE0055's broken text), and the verse used to be dropped.
    test "{m} with a verse on its line opens the stanza with that verse" do
      xml =
        import_word([
          "{e}Scène 1",
          "{p}DAPHNE {M}Pour te dire,",
          "{v}je te trouve;",
          "{M}nous vivions",
          "{v}sans fard,",
          "{p}TIRSIS {v}Oui."
        ])

      assert xml_texts(xml, "lg") == ["Pour te dire, je te trouve;", "nous vivions sans fard,"]

      assert speeches(xml) == [
               "DAPHNE Pour te dire, je te trouve; nous vivions sans fard,",
               "TIRSIS Oui."
             ]
    end

    # The Great Semiramis types the verse's own tag before {M}: "{v} {M}The savage roar". That
    # stored an empty verse before the stanza, numbered, and moved every later number by one.
    test "{m} after a verse's empty tag opens the stanza with that verse, of that tag" do
      xml =
        import_word([
          "{e}Scene 1",
          "{p}MENON {v} {M}The savage roar,",
          "{v}which ignites,",
          "{ti} {M}rose through",
          "{p}ZOPYRUS {tf}the air."
        ])

      assert xml_texts(xml, "lg") == ["The savage roar, which ignites,", "rose through"]

      assert [
               {%{"n" => "1"}, "The savage roar,"},
               {%{"n" => "2"}, "which ignites,"},
               {%{"part" => "I"}, "rose through"},
               _final
             ] = xml_elements(xml, "l")
    end

    test "{m} after a verse's empty tag at the end of a line opens the stanza with the next verse" do
      xml = import_word(["{e}Scene 1", "{p}FEBO {v} {M}", "{v}uno", "{v}dos"])

      assert [{%{"n" => "1", "rend" => "indent"}, "uno"}, {%{"n" => "2"}, "dos"}] =
               xml_elements(xml, "l")
    end

    # Question 75, answered 2026-12-10: as the 62 files indent the verse a stanza opens.
    test "the verse {m} opens is indented, an initial part too, a middle or final part not" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}DAPHNE {M}Pour te dire,",
          "{v}je te trouve;",
          "{m}",
          "{ti}nous vivions",
          "{p}TIRSIS {tf}sans fard,",
          "{M}{tm}et puis",
          "{v}Oui."
        ])

      assert for({%{"rend" => "indent"}, text} <- xml_elements(xml, "l"), do: text) ==
               ["Pour te dire,", "nous vivions"]
    end

    test "{m} with a verse on its line and no speaker open keeps the verse" do
      xml = import_word(["{e}Escena 1", "{m}sin hablante", "{v}todavía"])

      assert xml_texts(xml, "l", within: "lg") == ["sin hablante", "todavía"]
    end

    # A line opening with {M} that held a second {M} or prose raised a MatchError.
    test "a line opening with {m} keeps every verse and prose it holds" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}FEBO {v}cero",
          "{M}uno {M}dos",
          "{v}tres",
          "{M}{V}cuatro {PR}prosa"
        ])

      assert xml_texts(xml, "l") == ~w(cero uno dos tres cuatro)
      assert xml_texts(xml, "lg") == ["uno", "dos tres", "cuatro"]
      assert "prosa" in xml_texts(xml, "p")
    end

    # {ap} used to be parsed and then ignored.
    test "{ap} marks that paragraph's verse or prose as an aside" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}ANA {ap} {pr} aparte en prosa",
          "{p}REY  {v}en voz alta",
          "{ap} {v}aparte en verso"
        ])

      assert xml_texts(xml, "seg") == ["aparte en prosa", "aparte en verso"]
      assert Enum.all?(xml_elements(xml, "seg"), &match?({%{"type" => "aside"}, _}, &1))
      assert "en voz alta" in xml_texts(xml, "l")
    end

    # This read ((…)) as typed and dropped {ap}'s text until the owner decided, 2026-11-27,
    # that ((…)) is the aside it marks and {ap} before it the aside's delivery.
    test "((…)) marks the words spoken aside, the rest stays ordinary speech" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}RICARDO {pr}Muy bien. ((En realidad prefiero el verso. –)) Y entonces, ¿qué?"
        ])

      assert [{%{"type" => "aside"}, "En realidad prefiero el verso. –"}] =
               xml_elements(xml, "seg")

      assert [text] = xml_texts(xml, "p", within: "sp")
      assert text =~ "Muy bien."
      assert text =~ "Y entonces, ¿qué?"
      refute text =~ "(("
      refute text =~ "))"
    end

    test "{ap} before ((…)) is the aside's delivery" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}RICARDO {ap}(Aparte) {pr}Muy bien. ((En realidad…)) Y entonces."
        ])

      assert xml_texts(xml, "stage", within: "sp") == ["(Aparte)"]
      assert xml_texts(xml, "seg") == ["En realidad…"]
      assert [text] = xml_texts(xml, "p", within: "sp")
      assert text =~ "Muy bien."
    end

    test "((…)) inside a verse" do
      xml = import_word(["{e}Escena 1", "{p}DUQUE {v}Bien está ((y mal)) señor"])

      assert xml_texts(xml, "seg") == ["y mal"]
      assert [line] = xml_texts(xml, "l")
      assert line =~ "Bien está"
      assert line =~ "señor"
    end

    test "((…)) around a stage direction that splits a verse is one aside, the direction in it" do
      xml =
        import_word(["{e}Escena 1", "{p}FEBO {v}Uno ((¡ay! {ac}(Suspira) {v}qué pena)) fin"])

      assert [aside] = xml_texts(xml, "seg")
      assert in_order?(aside, ["¡ay!", "(Suspira)", "qué pena"])
      assert xml_texts(xml, "stage", within: "seg") == ["(Suspira)"]
      assert [line] = xml_texts(xml, "l")
      assert in_order?(line, ["Uno", "¡ay!", "fin"])
      refute line =~ "(("
      refute line =~ "))"
    end

    test "{ap} is the delivery of an aside a stage direction splits" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}FEBO {ap}(Aparte) {v}Uno ((¡ay! {ac}(Suspira) {v}qué pena)) fin"
        ])

      assert xml_texts(xml, "stage", within: "l") == ["(Aparte)", "(Suspira)"]
      assert [aside] = xml_texts(xml, "seg")
      assert aside =~ "qué pena"
      refute aside =~ "Uno"
    end

    test "an aside left open before a stage direction closes before it, not on it" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}FEBO {pr}Hola ((aparte {ac}(sale)",
          "{pr}que sigue)) y fin."
        ])

      assert xml_texts(xml, "seg") == ["aparte", "que sigue"]
      assert xml_texts(xml, "stage", within: "sp") == ["(sale)"]
    end

    # Word marks each paragraph aside on its own, so it says nothing of where an aside
    # ends: lines aside in a row are taken for one, as a TEI file with nothing else to go by.
    test "{ap} lines in a row are one aside, and a new speech starts another" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}ANA {ap} {v}uno",
          "{ap} {v}dos",
          "{p}REY {ap} {v}tres"
        ])

      assert for(
               {attrs, _} <- xml_elements(xml, "seg"),
               do: attrs["xml:id"] |> String.split("-") |> List.last()
             ) ==
               ["seg1", "seg2", "seg1"]
    end

    test "verse lines are numbered in order" do
      xml = import_word(["{e}Escena 1", "{p}FEBO  {v}Uno.", "{v}Dos.", "{p}ANA {v}Tres."])

      numbers =
        Enum.map(xml_elements(xml, "l"), fn {attrs, _} -> String.to_integer(attrs["n"]) end)

      assert numbers == [1, 2, 3]
    end

    # The import leaves numbering to the play's rule, as every save does (numbering spec).
    test "a play numbered by speech numbers each speech's first line" do
      xml =
        import_word(
          ["{e}Escena 1", "{p}FEBO  {v}Uno.", "{v}Dos.", "{p}ANA {v}Tres."],
          play_fixture(%{"numbering_type" => "S"})
        )

      assert for({attrs, _} <- xml_elements(xml, "l"), do: attrs["n"]) == ["1", nil, "2"]
    end

    # A Word import replaces the whole text, so no number in it was typed by hand: a Manual
    # play (every play stored before the numbering rule) is numbered by its rule and leaves
    # Manual, where it came out with no number at all.
    test "a Manual play brought in from Word is numbered by its rule" do
      play = play_fixture(%{"numbering_manual" => true})
      xml = import_word(["{e}Escena 1", "{p}FEBO  {v}Uno.", "{v}Dos."], play)

      assert for({attrs, _} <- xml_elements(xml, "l"), do: attrs["n"]) == ["1", "2"]
      refute Playcode.Catalogue.get_play!(play.id).numbering_manual
    end
  end

  describe "the speakers" do
    test "each new {p} opens a new speech, and each speaker becomes a character" do
      xml = import_word(["{e}Escena 1", "{p}FEBO  {v}Hello.", "{p}RICARDO  {v}Goodbye."])

      assert speeches(xml) == ["FEBO Hello.", "RICARDO Goodbye."]
      assert xml_texts(xml, "role") == ["FEBO", "RICARDO"]

      ids = Map.new(xml_elements(xml, "role"), fn {attrs, name} -> {name, attrs["xml:id"]} end)

      assert Enum.map(xml_elements(xml, "sp"), fn {attrs, _} -> attrs["who"] end) ==
               ["##{ids["FEBO"]}", "##{ids["RICARDO"]}"]
    end

    # Decided 2026-11-29: the corpus's files write one speaker in two cases (KENT and Kent
    # in Le Roi Lear), never two speakers.
    test "a name tagged {p} in another case is the same character, each speech as typed" do
      xml =
        import_word(["{e}Escena 1", "{p}FEBO {v}Uno.", "{p}Febo {v}Dos.", "{p}[febo] {v}Tres."])

      assert [{%{"xml:id" => id}, "FEBO"}] = xml_elements(xml, "role")
      assert xml_texts(xml, "speaker") == ["FEBO", "Febo", "[febo]"]

      assert for({attrs, _} <- xml_elements(xml, "sp"), do: attrs["who"]) ==
               List.duplicate("##{id}", 3)
    end

    # A character's xml:id is what every <sp who> cites. It keeps the name's letters
    # without their accents and puts a leading number last, as the corpus's editors do
    # ("1º Senatore" is senatore_1): an XML id may not start with a digit. A name with
    # neither letter nor digit gets a numbered id; an empty one stopped the import.
    test "a speaker's id keeps its letters, puts a number last, and is never empty" do
      xml =
        import_word([
          "{e}Escena 1",
          "{p}ABSALÓN  {v}Uno.",
          "{p}Alcibíades  {v}Dos.",
          "{p}1ª Dama  {v}Tres.",
          "{p}1.º HOMBRE  {v}Cuatro.",
          "{p}2me CITOYEN  {v}Cinco.",
          "{p}¿?  {v}Seis."
        ])

      assert Enum.map(xml_elements(xml, "role"), fn {attrs, _} -> attrs["xml:id"] end) ==
               ["absalon", "alcibiades", "dama_1", "hombre_1", "citoyen_2", "character_6"]
    end
  end

  describe "the divisions" do
    # {what, paragraphs, expected outline: [{div1 type, n, head, [scene heads]}]}
    @outlines [
      {"content with no act heading goes into a single act",
       ["{e}Escena 1", "{p}FEBO  {v}Hello."], [{"acto", "1", nil, ["Escena 1"]}]},
      {"{e} starts a scene", ["{e}Escena 1", "{p}FEBO  {v}Hi.", "{e}Escena 2", "{p}ANA  {v}Bye."],
       [{"acto", "1", nil, ["Escena 1", "Escena 2"]}]},
      {"plain-text act headings start acts",
       ["ACTO PRIMERO", "{e}Escena 1", "{p}A {v}x", "ACTO SEGUNDO", "{e}Escena 1", "{p}B {v}y"],
       [{"acto", "1", "ACTO PRIMERO", ["Escena 1"]}, {"acto", "2", "ACTO SEGUNDO", ["Escena 1"]}]},
      {"{A} starts an act, a jornada or a prologue by its wording",
       [
         "{A}PRÓLOGO",
         "{e}Escena 1",
         "{p}A {v}x",
         "{A}JORNADA PRIMERA",
         "{e}Escena 1",
         "{p}B {v}y"
       ],
       [
         {"prologo", nil, "PRÓLOGO", ["Escena 1"]},
         {"jornada", "1", "JORNADA PRIMERA", ["Escena 1"]}
       ]},
      {"an ordinal or an editor's bracket before the act word still starts an act",
       ["PRIMER ACTO", "{e}Escena 1", "{p}A {v}x", "[ACTO SEGUNDO]", "{e}Escena 1", "{p}B {v}y"],
       [{"acto", "1", "PRIMER ACTO", ["Escena 1"]}, {"acto", "2", "[ACTO SEGUNDO]", ["Escena 1"]}]},
      {"a jornada is a jornada wherever the word stands, tagged or not",
       [
         "{A}Primera Jornada",
         "{e}Escena 1",
         "{p}A {v}x",
         "[Jornada II]",
         "{e}Escena 1",
         "{p}B {v}y"
       ],
       [
         {"jornada", "1", "Primera Jornada", ["Escena 1"]},
         {"jornada", "2", "[Jornada II]", ["Escena 1"]}
       ]},
      {"a sentence naming an act does not start one",
       [
         "ACTO PRIMERO",
         "{e}Escena 1",
         "{p}A {v}x",
         "FIN DEL ACTO PRIMERO",
         "{e}Escena 2",
         "{p}B {v}y"
       ], [{"acto", "1", "ACTO PRIMERO", ["Escena 1", "Escena 2"]}]},
      {"prologues and epilogues are recognised in plain text, with or without 'The'",
       [
         "The Prologue to the King's Majesty",
         "{e}Escena 1",
         "{p}A {v}x",
         "{A}ACTO PRIMERO",
         "{e}Escena 1",
         "{p}B {v}y",
         "THE EPILOGUE",
         "{e}Escena 1",
         "{p}C {v}z"
       ],
       [
         {"prologo", nil, "The Prologue to the King's Majesty", ["Escena 1"]},
         {"acto", "1", "ACTO PRIMERO", ["Escena 1"]},
         {"epilogue", nil, "THE EPILOGUE", ["Escena 1"]}
       ]},
      {"{e} naming a prologue, epilogue or induction makes a top-level division, not a scene",
       [
         "{e}The Induction on the Stage",
         "{p}STAGE-KEEPER  {v}Welcome.",
         "{e}1.1",
         "{p}JOHN  {v}Hello.",
         "{e}EPILOGUE",
         "{p}NARRATOR  {v}Goodbye."
       ],
       [
         {"induction", nil, "The Induction on the Stage", []},
         {"acto", "1", "Act 1", ["1.1"]},
         {"epilogue", nil, "EPILOGUE", []}
       ]},
      {"M.N scene numbers start a new act at each new M",
       [
         "{e}1.1",
         "{p}A {v}a",
         "{e}1.2",
         "{p}B {v}b",
         "{e}2.1",
         "{p}C {v}c",
         "{e}3.1",
         "{p}D {v}d"
       ],
       [
         {"acto", "1", "Act 1", ["1.1", "1.2"]},
         {"acto", "2", "Act 2", ["2.1"]},
         {"acto", "3", "Act 3", ["3.1"]}
       ]},
      {"a prologue before M.N scenes leaves act numbering starting at 1",
       [
         "The Prologue",
         "{e}Prol.1",
         "{p}N {v}Welcome.",
         "{e}1.1",
         "{p}J {v}One.",
         "{e}2.1",
         "{p}J {v}Two."
       ],
       [
         {"prologo", nil, "The Prologue", ["Prol.1"]},
         {"acto", "1", "Act 1", ["1.1"]},
         {"acto", "2", "Act 2", ["2.1"]}
       ]},
      {"untagged text before the first act is not a division",
       ["EJERCICIO", "", "JORNADA I", "{e}Escena 1", "{p}FEBO  {v}Hello."],
       [{"jornada", "1", "JORNADA I", ["Escena 1"]}]},
      {"{e}THE END closes the play instead of opening a scene",
       ["{e}1.1", "{p}JOHN  {v}Hello.", "{e}THE END"], [{"acto", "1", "Act 1", ["1.1"]}]},
      {"{e}END OF THE FIRST ACT closes its act instead of opening a scene (The Great Semiramis)",
       [
         "{e}1.1",
         "{p}MENON  {v}One.",
         "{e}END OF THE FIRST ACT",
         "{e}2.1",
         "{p}MENON  {v}Two.",
         "{e}END OF THE TRAGEDY"
       ], [{"acto", "1", "Act 1", ["1.1"]}, {"acto", "2", "Act 2", ["2.1"]}]}
    ]

    for {what, paragraphs, expected} <- @outlines do
      @paragraphs paragraphs
      @expected expected

      test what do
        outline =
          @paragraphs
          |> import_word()
          |> outline()
          |> Enum.map(fn {attrs, head, scenes} ->
            {attrs["type"], attrs["n"], head, Enum.map(scenes, &elem(&1, 1))}
          end)

        assert outline == @expected
      end
    end

    test "a division with no scenes holds its speeches, stage directions and verse directly" do
      xml =
        import_word([
          "{e}Prologue",
          "{p}NARRATOR  {v}Welcome",
          "{v}to the fair.",
          "{ac}Exit Narrator.",
          "THE SCENE: SMITHFIELD",
          "{V}A line with no speaker.",
          "{e}1.1",
          "{p}JOHN  {v}Hello."
        ])

      assert [{%{"type" => "prologo"}, "Prologue", []}, {%{"type" => "acto"}, _, [_]}] =
               outline(xml)

      assert xml_texts(xml, "sp") |> hd() == "NARRATOR Welcome to the fair."
      assert xml_texts(xml, "stage") == ["Exit Narrator."]
      refute "Exit Narrator." in xml_texts(xml, "stage", within: "div2")

      assert xml_texts(xml, "l") == [
               "Welcome",
               "to the fair.",
               "A line with no speaker.",
               "Hello."
             ]
    end
  end

  # A paratext of kind "nota" until 2026-10-15; a file's nota now reads as a note on the
  # digital edition, so the Word import writes that word and its TEI comes back the same.
  test "text before the first scene becomes a paratext for the editor to sort" do
    xml =
      import_word([
        "BARTHOLOMEW FAIR",
        "Ben Jonson",
        "{PR}THE PROLOGUE TO THE KING",
        "{e}1.1",
        "{p}FEBO  {v}Hello."
      ])

    assert [{_, text}] =
             Enum.filter(
               xml_elements(xml, "div", within: "front"),
               &match?({%{"type" => "nota_edicion_digital"}, _}, &1)
             )

    refute text =~ "Front matter"
    assert text =~ "BARTHOLOMEW FAIR"
    assert text =~ "Ben Jonson"
    assert text =~ "THE PROLOGUE TO THE KING"
  end

  test "a document that opens with a scene has no front matter" do
    xml = import_word(["{e}Escena 1", "{p}FEBO  {v}Hello."])

    assert Enum.map(xml_elements(xml, "div", within: "front"), fn {a, _} -> a["type"] end) ==
             ["elenco"]
  end

  test "the import makes one cast list holding every character" do
    play = play_fixture()
    import_word(["{e}Escena 1", "{p}FEBO  {v}Hello.", "{p}ANA  {v}Bye."], play)

    assert [list] = Playcode.PlayContent.list_cast_lists(play.id)
    assert Enum.map(list.entries, & &1.name) == ~w(FEBO ANA)
    assert length(Playcode.PlayContent.list_characters(play.id)) == 2
  end

  test "importing again replaces the text and the characters" do
    play = play_fixture()
    import_word(["{e}Escena 1", "{p}FEBO  {v}Hello."], play)
    xml = import_word(["{e}Escena 1", "{p}RICARDO  {v}Goodbye.", "{v}See you."], play)

    assert speeches(xml) == ["RICARDO Goodbye. See you."]
    assert xml_texts(xml, "role") == ["RICARDO"]
  end

  # A .docx carries no identifiers; the export counts them, in the play's shape (problem 2).
  test "each verse gets an identifier in the play's shape" do
    number = 1000 + System.unique_integer([:positive])
    play = play_fixture(%{"code" => "EMOTHE#{number}", "language" => "en"})

    xml = import_word(["{e}Escena 1", "{p}FEBO  {v}uno", "{v}dos", "{p}ANA  {v}tres"], play)

    assert Enum.map(xml_elements(xml, "l"), fn {attrs, _} -> attrs["xml:id"] end) ==
             Enum.map(1..3, &"em#{number}-en-#{&1}")
  end

  # A play is made in the form, which gives it a note on the digital edition, and its
  # text then imported from Word, maybe more than once.
  test "importing again replaces its front matter and keeps a paratext typed by hand" do
    play = play_fixture()

    {:ok, _} =
      Playcode.Catalogue.create_paratext(%{
        play_id: play.id,
        kind: "dedicatoria",
        heading: "Al lector"
      })

    import_word(["Antigua portada", "{e}Escena 1", "{p}FEBO  {v}Hello."], play)
    xml = import_word(["Nueva portada", "{e}Escena 1", "{p}FEBO  {v}Hello."], play)

    paratexts =
      for {%{"type" => type}, text} <- xml_elements(xml, "div", within: "front"),
          type != "elenco",
          do: text

    # The front matter has no heading of its own: it once had "Front matter", in English, on every page.
    assert Enum.sort(paratexts) == ["Al lector", "Nueva portada"]
  end

  test "statistics count each character's speeches" do
    play = play_fixture()

    import_word(
      ["{e}Escena 1", "{p}FEBO  {v}Hello.", "{p}FEBO  {v}Again.", "{p}ANA  {v}Bye."],
      play
    )

    characters = Playcode.Statistics.get_statistics(play.id).data["characters"]

    assert Map.new(characters, &{&1["name"], &1["speeches"]}) == %{"FEBO" => 2, "ANA" => 1}
  end
end
