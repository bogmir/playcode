defmodule PlaycodeWeb.PlayShowLiveTest do
  use PlaycodeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Playcode.ImportHelpers

  import Playcode.TestFixtures, only: [bibliography_fixture: 2]

  alias Playcode.TestFixtures

  @italics ~w(Aminta Damone Egle Spela Fabia criados) ++
             ["The courtiers", "La Scena è in Atene.", "Dramatis Personae", "Actus Primus"]

  # The preview is for staff; a visitor is sent to log in (authorization_test.exs).
  setup %{conn: conn}, do: %{conn: log_in_user(conn, Playcode.TestFixtures.user_fixture())}

  describe "a play without a text" do
    test "says so where the text goes, and offers no statistics", %{conn: conn} do
      play = Playcode.TestFixtures.play_without_text_fixture()
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      assert has_element?(
               view,
               "#play-tab-text",
               t("EMOTHE does not hold the text of this play.")
             )

      refute has_element?(view, "button", t("Statistics"))
    end
  end

  test "the header's theme toggle and the breadcrumb are named in Spanish", %{conn: conn} do
    play = import_tei!(tei(body: "<div1 type=\"acto\" n=\"1\"><head>A</head></div1>"))
    TestFixtures.mark_complete!(play)
    {:ok, lv, _html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(lv, "button[aria-label='#{t("Toggle theme")}']")
    assert has_element?(lv, "nav[aria-label='#{t("Breadcrumb")}']")
  end

  # F3: the head names the play as the static site does; the page's own address is the
  # browser's to show, not the head's.
  test "the head names the play and its author, and prints no address", %{conn: conn} do
    play = TestFixtures.play_fixture(%{"is_complete" => true, "author_name" => "Lope de Vega"})
    {:ok, lv, html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(lv, "#meta-overview h1", play.title)
    assert has_element?(lv, "#meta-overview", "Lope de Vega")
    refute html =~ PlaycodeWeb.Endpoint.url() <> "/plays/#{play.code}"
  end

  test "italics in the text render as emphasis, without the storage markers", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <sp><speaker>ANA</speaker><lg><l n="1">Dulce <emph>sueño</emph> mío</l></lg></sp>
          </div1>
          """
        )
      )

    TestFixtures.mark_complete!(play)

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert "sueño" in (html
                       |> LazyHTML.from_fragment()
                       |> LazyHTML.query("em")
                       |> Enum.map(&LazyHTML.text/1))

    refute html =~ "&lt;&lt;"
  end

  # The lead researcher's review of a premarked French play (2026-11-29): a speech's opening
  # stage direction, printed centred on its own line, sat far from the name it qualifies.
  test "a speech's opening stage direction is printed on the speaker's line", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
          <sp><speaker>MARTA</speaker><stage>(A Felipe.)</stage><l n="1">Et avec quelle rapidité</l><stage>Sale.</stage></sp>
          <sp><stage>Canta.</stage><l n="2">Sin nombre</l></sp></div1>
          """
        )
      )

    TestFixtures.mark_complete!(play)

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")
    page = LazyHTML.from_fragment(html)

    texts =
      &(page |> LazyHTML.query(&1) |> Enum.map(fn el -> el |> LazyHTML.text() |> squish() end))

    assert texts.(".speaker [data-sd]") == ["(A Felipe.)"]
    assert texts.(".speaker > span:first-child") == ["MARTA"]
    assert texts.(".stage-direction") == ["(Sale.)", "(Canta.)"]

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
    hidden = view |> render_click("toggle_stage_directions") |> LazyHTML.from_fragment()

    assert hidden |> LazyHTML.query(".speaker") |> Enum.map(&squish(LazyHTML.text(&1))) == [
             "MARTA"
           ]
  end

  test "a stage direction gets parentheses only when it has none of its own", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><stage>(Vase.)</stage><stage>Sale Ana.</stage><stage>[Sale Blas.]</stage>
          <sp><speaker>REY</speaker><l n="1">Verso de prueba</l></sp></div1>
          """
        )
      )

    TestFixtures.mark_complete!(play)

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert ["(Vase.)", "(Sale Ana.)", "[Sale Blas.]"] ==
             html
             |> LazyHTML.from_fragment()
             |> LazyHTML.query(".stage-direction")
             |> Enum.map(&(&1 |> LazyHTML.text() |> String.split() |> Enum.join(" ")))
  end

  # B2 (questions 44, 61): the part keeps its step for a reader without scripts; the
  # AlignParts hook shows the invisible lead where the line has room.
  test "a shared line's later part carries the earlier part's words, hidden, and the fixed step",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <sp><speaker>ANA</speaker><lg><l n="1" part="I" rend="indent">Verso</l></lg></sp>
            <sp><speaker>BLAS</speaker><lg><l part="F">partido</l></lg></sp>
          </div1>
          """
        )
      )

    TestFixtures.mark_complete!(play)

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    part = view |> render() |> LazyHTML.from_document() |> LazyHTML.query(~s([data-part="F"]))
    assert part |> LazyHTML.attribute("class") |> hd() |> String.split() |> Enum.member?("part-f")
    ghost = LazyHTML.query(part, ~s(.ghost[aria-hidden="true"]))
    assert ghost |> LazyHTML.text() |> String.trim() == "Verso"
    # The opening part steps in (a stanza's first line), so its lead does too.
    assert ghost |> LazyHTML.attribute("class") |> hd() |> String.split() |> Enum.member?("pl-8")
    assert has_element?(view, ~s([phx-hook="AlignParts"]))
  end

  # Question 10: readers see every break of a paratext, as its file gives them.
  test "a paratext's line breaks are shown", %{conn: conn} do
    play =
      tei(
        front:
          ~s(<div type="dedicatoria"><p>The banished cavaliers!<lb/>A roving blade!</p></div>)
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    # A <br> since 2026-10-16, the one rule for a line break that the play text shares;
    # it used to be the \n itself, shown by the paratext's white-space: pre-line.
    assert html =~ ~r{The banished cavaliers!<br/?>A roving blade!}
  end

  test "a verse group's heading stands before its lines", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><sp><speaker>ITHOCLES</speaker><lg type="free"><head>A <emph>Song</emph></head><l n="1">Can you paint a thought?</l></lg></sp></div1>)
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert html |> LazyHTML.from_fragment() |> LazyHTML.text() =~ ~r/A Song\s*1?\s*Can you paint/
  end

  # Where emothe.uv.es prints them: after the text, each listed in the navigation, an
  # untitled one by its kind.
  test "the paratexts after the text follow it", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><head>ACTO I</head><sp><speaker>A</speaker><p>Verso final.</p></sp></div1>),
        back: """
        <div type="epilogo"><head>EPILOGUE</head><p>The banished <emph>cavaliers</emph>!</p></div>
        <div type="colofon"><p>Loado sea.</p></div>
        """
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, view, html} = live(conn, ~p"/plays/#{play.code}")

    assert [_text, after_text] = String.split(html, "Verso final.")
    assert after_text =~ ~r/EPILOGUE.*<em>cavaliers<\/em>.*Loado sea\./s
    assert has_element?(view, "nav a", "EPILOGUE")
    assert has_element?(view, "nav a", t("Colophon"))
  end

  # Question 30: the sonnet after Les Contents, a prose comedy, printed after the text as
  # verse with its closing formula, as emothe.uv.es printed it, and none of it the play's.
  test "a paratext in verse prints its lines and closing formula, and is not the play's verse",
       %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><head>ACTO I</head><sp><speaker>A</speaker><p>Réplica final.</p></sp></div1>),
        back: """
        <div type="epilogo"><head>SONNET</head>
          <lg><l>Réjouis-toi, Paris,</l><l>Un de tes citoyens</l></lg><trailer>FIN</trailer>
        </div>
        """
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert [_text, after_text] = String.split(html, "Réplica final.")
    assert after_text =~ ~r{SONNET.*Réjouis-toi, Paris,<br/?>Un de tes citoyens.*FIN}s
    assert Playcode.Catalogue.Play.form(play) == "prose"
  end

  # The researcher's review of 0756: its introduction ends with a note.
  test "a paratext's note is printed after it", %{conn: conn} do
    play =
      tei(
        front:
          ~s(<div type="introduccion_editor_digital"><p>Introducción.</p><note><p>NOTA: <emph>Œuvres</emph> de Rotrou.</p></note></div>),
        body: ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><p>Réplica.</p></sp></div1>)
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert html =~ ~r{Introducción\..*NOTA: <em>Œuvres</em> de Rotrou\..*Réplica\.}s
  end

  # TEI allows a trailer only at the end of its division: after the act's scenes.
  test "an act's closing formula follows its scenes", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><div2 type="escena"><head>Escena 1</head><sp><speaker>REY</speaker><l n="1">Verso de prueba</l></sp></div2><trailer>FIN DEL PRIMER ACTO</trailer></div1>)
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")
    assert html =~ ~r/Verso de prueba.*FIN DEL PRIMER ACTO/s
  end

  # As emothe.uv.es set them, an act's closing formula and a paratext's.
  test "a closing formula is centred and in italics", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><p>Réplica final.</p></sp><trailer>FIN DEL PRIMER ACTO</trailer></div1>),
        back:
          ~s(<div type="epilogo"><head>SONNET</head><lg><l>Réjouis-toi</l></lg><trailer>FIN</trailer></div>)
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")
    nodes = html |> LazyHTML.from_fragment() |> LazyHTML.query("main *")

    for formula <- ["FIN DEL PRIMER ACTO", "FIN"] do
      assert Enum.any?(nodes, fn node ->
               classes = node |> LazyHTML.attribute("class") |> Enum.flat_map(&String.split/1)

               String.trim(LazyHTML.text(node)) == formula and "text-center" in classes and
                 "italic" in classes
             end),
             "#{formula} is not centred and in italics"
    end
  end

  describe "an inline stage direction" do
    setup %{conn: conn} do
      play =
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <sp><speaker>CHIMÈNE</speaker><lg><l n="1"><stage>(A Léonor.)</stage>Allez l'entretenir.</l></lg></sp>
          </div1>
          """
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, view, html} = live(conn, ~p"/plays/#{play.code}")
      %{view: view, html: html}
    end

    defp squish(text), do: text |> String.replace(~r/\s+/u, " ") |> String.trim()

    test "reads in its line, set apart", %{html: html} do
      doc = LazyHTML.from_fragment(html)

      assert doc |> LazyHTML.query(".inline-stage") |> Enum.map(&LazyHTML.text/1) == [
               "(A Léonor.)"
             ]

      assert squish(LazyHTML.text(doc)) =~ "(A Léonor.) Allez l'entretenir."
      refute html =~ "&lt;stage"
    end

    # The checkbox is a plain input that pushes this event; LiveViewTest cannot click a label.
    test "goes when the stage directions are hidden, and the words stay", %{view: view} do
      html = render_click(view, "toggle_stage_directions")

      refute html =~ "(A Léonor.)"
      # The page's text, not its markup: the markup escapes the apostrophe.
      assert squish(html |> LazyHTML.from_fragment() |> LazyHTML.text()) =~ "Allez l'entretenir."
    end
  end

  describe "a paragraph partly aside" do
    setup %{conn: conn} do
      play =
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <sp><speaker>BEATRICE</speaker><p>Me consola. <seg type="aside">(Cielo, te ringrazio.)</seg> El me consola.</p></sp>
          </div1>
          """
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, view, html} = live(conn, ~p"/plays/#{play.code}")
      %{view: view, html: html}
    end

    test "reads whole, without its markers", %{html: html} do
      assert squish(html |> LazyHTML.from_fragment() |> LazyHTML.text()) =~
               "Me consola. (Cielo, te ringrazio.) El me consola."

      refute html =~ "&lt;aside"
    end

    # Hiding the asides used to hide a paragraph holding one, its other words with it.
    test "stays when the asides are hidden", %{view: view} do
      html = render_click(view, "toggle_asides")

      assert squish(html |> LazyHTML.from_fragment() |> LazyHTML.text()) =~ "El me consola."
    end

    # Regression: cutting a text at its asides dropped the printed lines' numbers, in 766
    # paragraphs of 87 plays, on every page and in every download.
    test "keeps the numbers of its printed lines", %{conn: conn} do
      play =
        tei(
          body: """
          <div1 type="acto" n="1"><head>Act I</head>
            <sp><speaker>SIR TOPHAS</speaker><p n="119">Well. <seg type="aside">A watch, quoth you? A</seg> <lb n="120"/><seg type="aside">man may watch.</seg></p></sp>
          </div1>
          """
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

      assert html
             |> LazyHTML.from_fragment()
             |> LazyHTML.query(".pn")
             |> Enum.map(&LazyHTML.text/1) ==
               ["119", "120"]
    end
  end

  describe "the asides' marks" do
    setup %{conn: conn} do
      play =
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <sp><speaker>A</speaker><lg>
              <l n="1"><seg type="aside">uno aparte</seg></l>
              <l n="2">dos <seg type="aside">medio aparte</seg> dicho</l>
              <l n="3">tres</l>
            </lg></sp>
            <sp><speaker>B</speaker><p><seg type="aside">Todo aparte.</seg></p></sp>
          </div1>
          """
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, view, html} = live(conn, ~p"/plays/#{play.code}")
      %{view: view, html: html}
    end

    test "a verse or paragraph all aside is marked whole, one partly aside by its words",
         %{html: html} do
      doc = LazyHTML.from_fragment(html)

      assert [verse, "Todo aparte."] =
               doc |> LazyHTML.query("div.aside") |> Enum.map(&squish(LazyHTML.text(&1)))

      assert verse =~ "uno aparte"
      assert doc |> LazyHTML.query("span.aside") |> Enum.map(&LazyHTML.text/1) == ["medio aparte"]
      assert LazyHTML.attribute(LazyHTML.query(doc, ".play-text"), "data-asides") == ["on"]
    end

    # The switch used to hide a paragraph all aside and leave a verse all aside as it was;
    # now it takes the marks off (app.css) and every word stays.
    test "the switch takes the marks off and hides no words", %{view: view} do
      doc = view |> render_click("toggle_asides") |> LazyHTML.from_fragment()

      assert LazyHTML.attribute(LazyHTML.query(doc, ".play-text"), "data-asides") == ["off"]
      assert squish(LazyHTML.text(doc)) =~ "uno aparte"
      assert squish(LazyHTML.text(doc)) =~ "Todo aparte."
    end
  end

  describe "prose line breaks and numbers" do
    setup %{conn: conn} do
      play =
        tei(
          body: """
          <div1 type="acto" n="1"><head>Act II</head>
            <sp><speaker>HAMLET</speaker><p n="1319">Beggar that I am, <lb n="1320"/>but I thank you. <lb/>Come, come.</p></sp>
          </div1>
          """
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, view, html} = live(conn, ~p"/plays/#{play.code}")
      %{view: view, html: html}
    end

    test "a break is a new line and the numbers show where printed lines start", %{html: html} do
      doc = LazyHTML.from_fragment(html)

      assert doc |> LazyHTML.query(".pn") |> Enum.map(&LazyHTML.text/1) == ["1319", "1320"]
      # The page's HTML as LiveViewTest serialises it: a void <br> may come out as <br/>.
      assert html =~ ~r{thank you\.<br/?>Come, come\.}
      refute html =~ "&lt;lb"
    end

    # The checkbox is a plain input that pushes this event, as the stage directions' does.
    test "the numbers go when the line numbers are hidden, and the words stay", %{view: view} do
      html = render_click(view, "toggle_line_numbers")
      doc = LazyHTML.from_fragment(html)

      assert doc |> LazyHTML.query(".pn") |> Enum.count() == 0
      assert squish(LazyHTML.text(doc)) =~ "Beggar that I am, but I thank you."
    end
  end

  # The line's markup is built by hand (PlayText.part_html/2), not by HEEx, so nothing
  # else escapes it. The assertions read the raw HTML: LazyHTML.text decodes it again and
  # passes whether the page escaped or not.
  test "text typed with markup characters is escaped, in a line, in italics and in a stage", %{
    conn: conn
  } do
    play =
      tei(
        body: """
        <div1 type="acto" n="1"><head>Acto I</head>
          <sp><speaker>ANA</speaker><lg><l n="1">Di &lt;script&gt;alert(1)&lt;/script&gt; &amp; "adiós" <emph>&lt;b&gt;fuerte</emph> <stage type="delivery">(&lt;script&gt;alert(2)&lt;/script&gt; &amp; "bajo" <emph>&lt;i&gt;x</emph>)</stage></l></lg></sp>
        </div1>
        """
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, view, html} = live(conn, ~p"/plays/#{play.code}")

    for html <- [html, render(view)] do
      assert html =~ "Di &lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;adiós&quot;"
      assert html =~ "<em>&lt;b&gt;fuerte</em>"

      # Each piece of a stage is in a span of its own, an italic one included.
      # data-sd since 2026-11-02: the arrows that step through the stage directions find
      # an inline one by it (`data-sd=""` once render/1 has parsed the page).
      assert html =~
               ~r|<span class="inline-stage" data-sd(="")?>\(&lt;script&gt;alert\(2\)&lt;/script&gt; &amp; &quot;bajo&quot; </span>|

      assert html =~ ~r|<span class="inline-stage" data-sd(="")?><em>&lt;i&gt;x</em></span>|

      refute html =~ "<script>alert"
      refute html =~ "<b>fuerte"
      refute html =~ "<i>x"
    end
  end

  test "a note is a number after its word, opening the note with its type, term and text",
       %{conn: conn} do
    play =
      tei(
        body: """
        <div1 type="acto" n="1"><head>Acto I</head>
          <sp><speaker>ANA</speaker><lg><l n="1">Nous voyent<note n="6089" type="traductor"><term>voyent</term><p>Forma arcaica.</p></note> dans la ville</l></lg></sp>
        </div1>
        """
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")
    doc = LazyHTML.from_fragment(html)
    squish = &(&1 |> String.replace(~r/\s+/u, " ") |> String.trim())

    assert [target] =
             doc
             |> LazyHTML.query(~s(button[aria-label="#{t("Translator's note")} 1"]))
             |> LazyHTML.attribute("popovertarget")

    note = squish.(doc |> LazyHTML.query("#" <> target) |> LazyHTML.text())
    assert note =~ t("Translator's note")
    assert note =~ "voyent"
    assert note =~ "Forma arcaica."

    assert squish.(LazyHTML.text(doc)) =~ "Nous voyent1 dans la ville"
    assert doc |> LazyHTML.text() |> String.split("Forma arcaica.") |> length() == 2
  end

  test "the Notes view prints a glossed word in italics as italics", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">Nous voyent<note n="2" type="editor"><term><emph>voyent</emph></term><p>Forma arcaica.</p></note> dans la ville</l></sp></div1>)
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    html = view |> element("#play-sections-panel button", t("Notes")) |> render_click()

    refute html =~ "&lt;&lt;"

    assert "voyent" in (html
                        |> LazyHTML.from_fragment()
                        |> LazyHTML.query("#play-tab-notes em")
                        |> Enum.map(&LazyHTML.text/1))
  end

  describe "the Notes view" do
    setup %{conn: conn} do
      play =
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <div2 type="escena" n="1"><head>Escena 1</head>
              <sp><speaker>ANA<note n="1" type="sin_tipo"><p>La dama.</p></note></speaker>
                <lg><l n="12">Nous voyent<note n="2" type="traductor"><term>voyent</term><p>Forma arcaica.</p><p>Dos sílabas.</p></note> dans la ville</l></lg>
                <lg><l n="13">Ni un ratón se ha movido.<note n="3" type="traductor"><p>De soldado.</p></note></l></lg>
              </sp>
            </div2>
          </div1>
          """
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      %{view: view}
    end

    defp open_notes(view),
      do: view |> element("#play-sections-panel button", t("Notes")) |> render_click()

    defp texts(doc, selector),
      do: doc |> LazyHTML.query(selector) |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))

    defp listed(html) do
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#play-tab-notes li")
      |> Enum.map(&(&1 |> LazyHTML.text() |> String.replace(~r/\s+/u, " ") |> String.trim()))
    end

    test "lists every note: number, type, glossed word, where it is, and its text", %{
      view: view
    } do
      html = open_notes(view)
      doc = LazyHTML.from_fragment(html)

      assert doc |> LazyHTML.query("#play-tab-notes li") |> LazyHTML.attribute("value") ==
               ["1", "2", "3"]

      # Each part by itself: LiveViewTest drops the spaces between tags.
      parts = fn selector -> texts(doc, "#play-tab-notes li " <> selector) end

      # A type with no label of its own is a plain Note.
      assert parts.("b") == [t("Note"), t("Translator's note"), t("Translator's note")]

      assert parts.("i") == ["ANA", "voyent", "movido"]

      assert parts.("button") == [
               "Acto I, Escena 1",
               "Acto I, Escena 1, #{t("line %{n}", n: 12)}",
               "Acto I, Escena 1, #{t("line %{n}", n: 13)}"
             ]

      assert parts.("p + p") == ["La dama.", "Forma arcaica.", "Dos sílabas.", "De soldado."]
    end

    test "filters by type", %{view: view} do
      open_notes(view)

      html =
        view
        |> element("#play-tab-notes button", t("Translator's note"))
        |> render_click()

      assert [voyent, movido] = listed(html)
      assert voyent =~ "voyent"
      assert movido =~ "movido"

      assert texts(LazyHTML.from_fragment(html), "#play-tab-notes [role=group] button") == [
               t("All"),
               t("Note"),
               t("Translator's note")
             ]

      html = view |> element("#play-tab-notes button", t("All")) |> render_click()
      assert length(listed(html)) == 3
    end

    test "takes the reader back to the note's word in the text", %{view: view} do
      open_notes(view)

      html =
        view
        |> element(
          "#play-tab-notes li:nth-child(2) button",
          "Acto I, Escena 1, #{t("line %{n}", n: 12)}"
        )
        |> render_click()

      assert_push_event(view, "scroll-to", %{id: "nref-" <> _ = id})
      assert html |> LazyHTML.from_fragment() |> LazyHTML.query("#play-tab-text") |> Enum.any?()

      assert html |> LazyHTML.from_fragment() |> LazyHTML.query("#" <> id) |> LazyHTML.text() ==
               "2"
    end

    test "ignores a note id that is not the play's", %{view: view} do
      open_notes(view)
      render_click(view, "show_note", %{"id" => Ecto.UUID.generate()})

      refute_push_event(view, "scroll-to", _)
      assert has_element?(view, "#play-tab-notes")
    end
  end

  test "a note in a division with no heading is placed by the division's type", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="3">uno<note n="1" type="editor"><p>Glosa.</p></note></l></sp></div1>)
      )
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
    view |> element("#play-sections-panel button", t("Notes")) |> render_click()

    assert has_element?(view, "#play-tab-notes li button", "Acto, #{t("line %{n}", n: 3)}")
  end

  test "a play without notes has no Notes view", %{conn: conn} do
    play =
      tei(body: ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="1">uno</l></sp></div1>))
      |> import_tei!()
      |> TestFixtures.mark_complete!()

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    refute has_element?(view, "#play-sections-panel button", t("Notes"))
  end

  describe "a note's number, wherever its word is" do
    # One note in each place the page draws text: an act heading, a stage direction, a
    # scene heading, a speaker, a verse line, a prose paragraph and a trailer.
    setup %{conn: conn} do
      play =
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I<note n="1" type="autor"><p>Del encabezado.</p></note></head>
            <stage>Salen todos<note n="2" type="editor"><p>Del acto.</p></note></stage>
            <div2 type="escena" n="1"><head>Escena<note n="3" type="traductor"><p>Del título.</p></note> 1</head>
              <sp><speaker>ANA<note n="4" type="editor_critico"><p>Del hablante.</p></note></speaker><lg><l n="1">verso<note n="5" type="editor_digital"><p>Del verso.</p></note></l></lg></sp>
              <sp><speaker>BLAS</speaker><p>prosa<note n="6"><p>De la prosa.</p></note></p></sp>
              <trailer>FIN<note n="7" type="autor"><p>Del cierre.</p></note></trailer>
            </div2>
          </div1>
          """
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")
      %{doc: LazyHTML.from_fragment(html)}
    end

    # The text of the note a button opens, by the button's label, within `within`.
    defp opened_by(doc, label, within) do
      assert [target] =
               doc
               |> LazyHTML.query(~s(#{within} button[aria-label="#{label}"]))
               |> LazyHTML.attribute("popovertarget"),
             "no #{within} button labelled #{label}"

      doc |> LazyHTML.query("#" <> target) |> LazyHTML.text()
    end

    test "an act heading, a scene heading, a stage direction, a speaker, a line, a paragraph and a trailer each carry theirs",
         %{doc: doc} do
      text = doc |> LazyHTML.text() |> String.replace(~r/\s+/u, " ")

      assert opened_by(doc, "#{t("Author's note")} 1", "h2") =~ "Del encabezado."
      assert text =~ "Acto I1"

      assert opened_by(doc, "#{t("Editor's note")} 2", "main") =~ "Del acto."
      assert text =~ "Salen todos2"

      assert opened_by(doc, "#{t("Translator's note")} 3", "h3") =~ "Del título."
      assert text =~ "Escena3 1"

      assert opened_by(doc, "#{t("Critical editor's note")} 4", "main") =~ "Del hablante."
      assert text =~ "ANA4"

      assert opened_by(doc, "#{t("Digital editor's note")} 5", "main") =~ "Del verso."
      assert text =~ "verso5"

      assert opened_by(doc, "#{t("Note")} 6", "main") =~ "De la prosa."
      assert text =~ "prosa6"

      assert opened_by(doc, "#{t("Author's note")} 7", "main") =~ "Del cierre."
      assert text =~ "FIN7"
    end

    test "the notes are listed once each, in reading order: the speaker's before the lines'",
         %{doc: doc} do
      assert doc |> LazyHTML.query("li[popover]") |> LazyHTML.attribute("value") ==
               Enum.map(1..7, &to_string/1)

      ids = doc |> LazyHTML.query("li[popover]") |> LazyHTML.attribute("id")
      assert ids == Enum.uniq(ids)
    end
  end

  test "the play's form is the curator's when one is set", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="1">un verso</l></sp></div1>)
        )
      )

    {:ok, _} = Playcode.Catalogue.update_play(play, %{form: "mixed"})
    TestFixtures.mark_complete!(play)
    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert html =~ t("Verse and prose")
  end

  test "renders navigation panel with metadata and play section links", %{conn: conn} do
    %{play: play, act: act, scene: scene} = TestFixtures.play_with_structure_fixture()

    TestFixtures.mark_complete!(play)

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(view, "#play-sections-panel")
    assert has_element?(view, "#scroll-spy-nav a[href='#meta-overview']")
    assert has_element?(view, "#scroll-spy-nav a[href='#div-#{act.id}']")
    assert has_element?(view, "#scroll-spy-nav a[href='#div-#{scene.id}']")
  end

  test "tab navigation switches between text and statistics", %{conn: conn} do
    %{play: play} = TestFixtures.play_with_structure_fixture()

    TestFixtures.mark_complete!(play)

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(view, "#play-tab-text")
    refute has_element?(view, "#play-tab-statistics")

    view
    |> element("#scroll-spy-nav button[phx-value-tab='statistics']")
    |> render_click()

    assert has_element?(view, "#play-tab-statistics")
    refute has_element?(view, "#play-tab-text")

    view
    |> element("#scroll-spy-nav button[phx-value-tab='text']")
    |> render_click()

    assert has_element?(view, "#play-tab-text")
    refute has_element?(view, "#play-tab-statistics")
  end

  describe "the outline" do
    setup do
      play = outline_xml() |> import_tei!() |> TestFixtures.mark_complete!()
      %{play: play}
    end

    defp text_tab(view), do: view |> element("#play-tab-text") |> render()

    test "the text prints the outline in its file's order", %{conn: conn, play: play} do
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      assert in_order?(text_tab(view), outline_headings())
    end

    test "each cast list prints only its own entries", %{conn: conn, play: play} do
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      text = text_tab(view)

      assert occurrences(text, "dama") == 1
      assert occurrences(text, "de hombre") == 1
      assert occurrences(text, "Músicos") == 1
      assert occurrences(text, "Criados") == 1
      assert in_order?(text, ["PERSONAS", "ANA", "Criados", "BLAS", "CRISPÍN", "Músicos"])
    end

    test "the navigation has an entry per item of the outline, in order",
         %{conn: conn, play: play} do
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      expected =
        for item <-
              Playcode.Outline.items(
                Playcode.Catalogue.list_paratexts(play.id),
                Playcode.PlayContent.list_top_divisions(play.id)
              ),
            target <- outline_targets(item),
            do: "##{target}"

      links =
        view
        |> element("#scroll-spy-nav")
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("a")
        |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))
        |> Enum.filter(&String.starts_with?(&1, ["#div-", "#paratext-"]))

      assert links == expected
    end

    defp outline_targets(%Playcode.Catalogue.Paratext{id: id}), do: ["paratext-#{id}"]

    defp outline_targets(division),
      do: ["div-#{division.id}" | Enum.map(division.children, &"div-#{&1.id}")]
  end

  # Where emothe.uv.es prints it: after the cast list, once, not among the front matter
  # above the text.
  test "the scene of the action follows the cast list", %{conn: conn} do
    play =
      import_tei!(
        tei(
          front: """
          <div type="dedicatoria"><head>Al lector</head><p>Dedicada.</p></div>
          <div type="elenco"><castList><castItem><role xml:id="DON">Don Juan</role></castItem></castList></div>
          <set><head>SCENE:</head><p>An English wood.</p></set>
          """
        )
      )

    TestFixtures.mark_complete!(play)
    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert [_before_cast, after_cast] = String.split(html, "Don Juan")
    assert [_, _] = String.split(after_cast, "SCENE:")
    assert [_, _] = String.split(after_cast, "An English wood.")
    refute html =~ ~r/An English wood.*An English wood/s
  end

  test "without a cast list, the scene of the action is printed with the front matter",
       %{conn: conn} do
    play = import_tei!(tei(front: "<set><p>An English wood.</p></set>"))

    TestFixtures.mark_complete!(play)
    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert html =~ "An English wood."
  end

  # Stored as <<…>>, as in the play's lines, and printed as italics, never as the markers:
  # the sidebar lists a heading in plain text.
  test "italics outside the text are printed as italics", %{conn: conn} do
    play =
      import_tei!(
        tei(
          source_desc:
            "<bibl><title><emph>Aminta</emph></title><note>Tasso. <emph>Aminta</emph>. Venezia.</note></bibl>",
          front: """
          <div type="dedicatoria"><head>A <emph>Damone</emph></head><p>Dedica <emph>Egle</emph>.</p></div>
          <div type="elenco"><head><emph>Dramatis Personae</emph></head><p>Hablan <emph>Fabia</emph>:</p><castList>
            <castItem><role xml:id="CORT"><emph>The courtiers</emph></role><roleDesc>(<emph>Spela</emph>), a servant</roleDesc></castItem>
          </castList><note><p>Con <emph>criados</emph>.</p></note></div>
          <set><p><emph>La Scena è in Atene.</emph></p></set>
          """,
          body:
            ~s(<div1 type="acto" n="1"><head><emph>Actus Primus</emph></head><sp><speaker>CORT</speaker><p>Texto.</p></sp></div1>)
        )
      )

    TestFixtures.mark_complete!(play)
    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    refute html =~ "&lt;&lt;"
    ems = html |> LazyHTML.from_fragment() |> LazyHTML.query("em") |> Enum.map(&LazyHTML.text/1)

    for italic <- @italics, do: assert(italic in ems, italic)
  end

  # "Procedencia" on emothe.uv.es, whose pages stopped printing it years ago: the source's
  # reference says it now. Kept in the file and the sources tab, printed nowhere (question
  # 24, answered 2026-10-21).
  test "a source never says where its digital text came from", %{conn: conn} do
    play =
      import_tei!(
        tei(
          source_desc: """
          <bibl><title>Aminta</title><note>Tasso, Torquato. Aminta.</note>
            <distributor>IntraText Digital Library</distributor></bibl>
          <bibl><title>Hamlet</title><distributor>Texto base</distributor></bibl>
          <bibl><title>El pastor fido</title><distributor>ProcedenciaFuente</distributor></bibl>
          """
        )
      )

    TestFixtures.mark_complete!(play)
    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(view, "#meta-sources", "Tasso, Torquato. Aminta.")
    refute has_element?(view, "#meta-sources", "IntraText Digital Library")
    refute has_element?(view, "#meta-sources", "Texto base")
    refute has_element?(view, "#meta-sources", "ProcedenciaFuente")
  end

  # As the published site prints them, since 2026-11-23; the project direction stays in the
  # file's header only (2026-11-25).
  test "the edition credits each part of the work, names forename first", %{conn: conn} do
    play =
      import_tei!(
        tei(
          title_stmt: """
          <principal>Oleza Simó, Joan</principal>
          <respStmt><resp>Edición digital de</resp><persName>Ros Ferrer, Violeta</persName></respStmt>
          """,
          source_desc: """
          <bibl><title>A secreto agravio</title>
            <editor role="canon60">Fernández Mosquera, Santiago</editor></bibl>
          """
        )
      )

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(view, "#meta-editors", "Edición digital: Violeta Ros Ferrer")

    assert has_element?(
             view,
             "#meta-editors",
             "Edición digital para CANON 60: Santiago Fernández Mosquera"
           )

    refute has_element?(view, "#meta-editors", "Oleza")
  end

  test "metadata links appear when metadata exists", %{conn: conn} do
    play = TestFixtures.play_with_metadata_fixture()

    TestFixtures.mark_complete!(play)

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(view, "#scroll-spy-nav a[href='#meta-sources']")
    assert has_element?(view, "#scroll-spy-nav a[href='#meta-editors']")
    # A paratext is no longer metadata: it stands in the outline, linked by its own id.
    [paratext] = Playcode.Catalogue.get_play_with_all!(play.id).paratexts
    assert has_element?(view, "#scroll-spy-nav a[href='#paratext-#{paratext.id}']")
  end

  test "renders the research metadata panel when the play has a historical time", %{conn: conn} do
    play =
      TestFixtures.play_fixture(%{
        "historical_time" => "antiguedad_clasica",
        "historical_time_note" => "First century BC."
      })

    TestFixtures.mark_complete!(play)

    {:ok, view, html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(view, "#meta-study")
    assert has_element?(view, "#scroll-spy-nav a[href='#meta-study']")
    # The page renders in Spanish by default, so the vocabulary label is translated.
    assert html =~ "Antigüedad clásica"
    assert html =~ "First century BC."
  end

  test "omits the research metadata panel when there is no historical time", %{conn: conn} do
    play = TestFixtures.play_fixture()

    TestFixtures.mark_complete!(play)

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    refute has_element?(view, "#meta-study")
    refute has_element?(view, "#scroll-spy-nav a[href='#meta-study']")
  end

  test "shows the composition date range", %{conn: conn} do
    play =
      TestFixtures.play_fixture(%{
        "code" => "AL7000042",
        "composition_date_from" => 1606,
        "composition_date_to" => 1607,
        "composition_date_note" => "1606; 1607"
      })

    TestFixtures.mark_complete!(play)

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    # Inside the study section, after its label: not merely somewhere on the page, where
    # a code or a line number could match.
    study = view |> element("#meta-study") |> render()
    assert study =~ ~r/#{t("Composition")}.*?1606–1607/s
    assert study =~ "1606; 1607"
  end

  test "collapses a single year", %{conn: conn} do
    play =
      TestFixtures.play_fixture(%{
        "code" => "AL7000043",
        "composition_date_from" => 1614,
        "composition_date_to" => 1614
      })

    TestFixtures.mark_complete!(play)

    {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")

    assert html =~ "1614"
    refute html =~ "1614–1614"
  end

  # The changeset permits a note with no years, and the FileMaker sync writes exactly
  # that (EMOTHE0341_EastwardHo). Without this the value is invisible to every reader.
  test "a note with no years still renders, with its own section and sidebar entry", %{conn: conn} do
    play =
      TestFixtures.play_fixture(%{
        "code" => "AL7000045",
        "composition_date_note" => "¿1694? y ¿1605?"
      })

    TestFixtures.mark_complete!(play)

    {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

    assert has_element?(view, "#scroll-spy-nav a[href='#meta-study']")

    assert view |> element("#meta-study") |> render() =~
             ~r/#{t("Composition")}.*?¿1694\? y ¿1605\?/s
  end

  describe "the places panel" do
    test "is absent when the play has no places", %{conn: conn} do
      play = Playcode.TestFixtures.play_fixture()
      TestFixtures.mark_complete!(play)
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      refute has_element?(view, "#meta-places")
    end

    test "lists settings before mentions, with breadcrumb and note", %{conn: conn} do
      play = Playcode.TestFixtures.play_fixture()

      italy =
        Playcode.TestFixtures.place_fixture(%{"name" => "Italia", "type" => "country"})

      roma =
        Playcode.TestFixtures.place_fixture(%{"name" => "Roma", "parent_place_id" => italy.id})

      miseno = Playcode.TestFixtures.place_fixture(%{"name" => "Miseno"})

      Playcode.TestFixtures.play_place_fixture(play, miseno, %{
        "role" => "mentioned",
        "note" => "Named, not staged."
      })

      Playcode.TestFixtures.play_place_fixture(play, roma, %{"role" => "setting"})

      TestFixtures.mark_complete!(play)

      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      places = view |> element("#meta-places") |> render()
      assert places =~ t("Places")
      assert places =~ "Roma, Italia"
      assert places =~ "Named, not staged."

      # settings first, whatever order they were linked in
      assert :binary.match(places, "Roma") < :binary.match(places, "Miseno")
    end

    test "a place's historical state is printed, today's names in brackets", %{conn: conn} do
      play = Playcode.TestFixtures.play_fixture()
      europa = Playcode.TestFixtures.place_fixture(%{"name" => "Europa", "type" => "continent"})

      italia =
        Playcode.TestFixtures.place_fixture(%{
          "name" => "Italia",
          "type" => "country",
          "parent_place_id" => europa.id
        })

      roma =
        Playcode.TestFixtures.place_fixture(%{"name" => "Roma", "parent_place_id" => italia.id})

      republica =
        Playcode.TestFixtures.place_fixture(%{
          "name" => "República romana",
          "type" => "country",
          "parent_place_id" => europa.id
        })

      Playcode.TestFixtures.play_place_fixture(play, roma, %{
        "historical_state_id" => republica.id
      })

      TestFixtures.mark_complete!(play)

      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      assert render(element(view, "#meta-places")) =~
               "Roma, República romana, Europa (hoy Italia)"
    end

    test "a fictional place is marked", %{conn: conn} do
      play = Playcode.TestFixtures.play_fixture()

      atlantis =
        Playcode.TestFixtures.place_fixture(%{
          "name" => "Atlántida",
          "type" => "island",
          "is_fictional" => "true"
        })

      Playcode.TestFixtures.play_place_fixture(play, atlantis)

      TestFixtures.mark_complete!(play)

      {:ok, _view, html} = live(conn, ~p"/plays/#{play.code}")
      assert html =~ t("Fictional")
    end
  end

  test "shows the play's text: acts, speakers, verses and stage directions", %{conn: conn} do
    play =
      Playcode.ImportHelpers.import_tei!(
        Playcode.ImportHelpers.tei(
          body: """
          <div1 type="acto" n="1"><head>ACTO PRIMERO</head>
            <div2 type="escena" n="1"><head>ESCENA I</head>
              <stage>Salen el Rey y la Reina</stage>
              <sp><speaker>REY</speaker><lg><l n="1">Aquí comienza el verso</l></lg></sp>
              <sp><speaker>REINA</speaker><p>Y aquí la prosa.</p></sp>
            </div2>
          </div1>
          """
        )
      )

    TestFixtures.mark_complete!(play)

    {:ok, _lv, html} = live(conn, ~p"/plays/#{play.code}")

    for text <- [
          "ACTO PRIMERO",
          "ESCENA I",
          "REY",
          "REINA",
          "Salen el Rey y la Reina",
          "Aquí comienza el verso",
          "Y aquí la prosa."
        ] do
      assert html =~ text
    end
  end

  describe "the bibliography panel" do
    test "is absent when the play has none", %{conn: conn} do
      play = Playcode.TestFixtures.play_fixture()
      TestFixtures.mark_complete!(play)
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      refute has_element?(view, "#meta-bibliography")
      refute has_element?(view, ~s(a[href="#meta-bibliography"]))
    end

    test "lists the citations by kind, with its own sidebar entry, and no researcher's note", %{
      conn: conn
    } do
      play = Playcode.TestFixtures.play_fixture()

      Playcode.TestFixtures.bibliography_fixture(
        play,
        %{
          "monogr_author" => "Oleza, Joan",
          "monogr_title" => "Teatro y prácticas escénicas",
          "public_note" => "Reimpreso en 1990",
          "note" => "Revisar la fecha"
        },
        %{"note" => "Préstamo interbibliotecario"}
      )

      TestFixtures.mark_complete!(play)

      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      section = view |> element("#meta-bibliography") |> render()

      assert section =~ t("Criticism")
      assert section =~ "Oleza, Joan. Teatro y prácticas escénicas."
      assert section =~ "Reimpreso en 1990."
      refute section =~ "Revisar la fecha"
      refute section =~ "Préstamo interbibliotecario"
      assert has_element?(view, ~s(a[href="#meta-bibliography"]), t("Bibliography"))
    end
  end

  # Question 26: readers see the notes on the edition (the licence and the editors'
  # reminders left them, tasks A4 and A6); a witness list is printed whole.
  describe "the notes on the edition" do
    test "are printed with their italics and line breaks, with a sidebar entry", %{conn: conn} do
      {:ok, play} =
        Playcode.Catalogue.update_play(TestFixtures.play_fixture(), %{
          edition_notes: [
            "Con correcciones de <<Guillermo>> Carrascón.",
            "Texto base:\nQ1, 1604."
          ]
        })

      TestFixtures.mark_complete!(play)
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      section = view |> element("#meta-edition-notes") |> render()

      assert section =~ "Con correcciones de <em>Guillermo</em> Carrascón."
      assert section =~ "Texto base:<br/>Q1, 1604."
      assert has_element?(view, ~s(a[href="#meta-edition-notes"]), t("Notes on the edition"))
    end

    test "are absent when the play has none", %{conn: conn} do
      play = TestFixtures.mark_complete!(TestFixtures.play_fixture())
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      refute has_element?(view, "#meta-edition-notes")
      refute has_element?(view, ~s(a[href="#meta-edition-notes"]))
    end
  end

  describe "the witnesses panel" do
    test "is absent when the play has none", %{conn: conn} do
      play = TestFixtures.mark_complete!(TestFixtures.play_fixture())
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      refute has_element?(view, "#meta-witnesses")
      refute has_element?(view, ~s(a[href="#meta-witnesses"]))
    end

    test "lists the witnesses as emothe.uv.es prints them, with a sidebar entry, no siglum or type",
         %{conn: conn} do
      play = TestFixtures.play_fixture()

      {:ok, _} =
        Playcode.Witnesses.create_witness(%{
          "play_id" => play.id,
          "siglum" => "Q1",
          "witness_type" => "loose",
          "title" => "THE Tragicall Historie of HAMLET",
          "date" => "1603"
        })

      {:ok, _} =
        Playcode.Witnesses.create_witness(%{
          "play_id" => play.id,
          "title" => "El conde de Sex",
          "shelfmark" => "16722"
        })

      TestFixtures.mark_complete!(play)
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      section = view |> element("#meta-witnesses") |> render()

      assert section =~ "<em>THE Tragicall Historie of HAMLET</em>. 1603."
      assert section =~ "<em>El conde de Sex</em>. Archivo: 16722."
      refute section =~ "Q1"
      refute section =~ PlaycodeWeb.PlayLabels.witness_type_label("loose")
      assert has_element?(view, ~s(a[href="#meta-witnesses"]), t("Witnesses"))
    end
  end

  describe "the performances panel" do
    test "is absent when the play has none", %{conn: conn} do
      play = TestFixtures.mark_complete!(TestFixtures.play_fixture())
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      refute has_element?(view, "#meta-performances")
      refute has_element?(view, ~s(a[href="#meta-performances"]))
    end

    test "prints each performance as a line, its cast and note, and its source once below", %{
      conn: conn
    } do
      play = TestFixtures.play_fixture()

      source =
        TestFixtures.catalogue_fixture(%{
          "monogr_title" => "CATCOM",
          "public_note" => "Copyright DICAT."
        })

      {:ok, company} =
        Playcode.Performances.find_or_create_company(
          "Troupe del Roi #{System.unique_integer([:positive])}"
        )

      {:ok, actor} =
        Playcode.Performances.find_or_create_actor(%{
          "surname" => "Poquelin",
          "nickname" => "Molière"
        })

      for date <- ["1610", "1611"] do
        performance =
          TestFixtures.performance_fixture(play, %{
            "date_text" => date,
            "venue" => "Globe or Blackfriars",
            "company_id" => company.id,
            "venue_type" => "commercial_theatre",
            "note" => "The play was hissed.",
            "source_entry_id" => source.id,
            "source_volume" => "6",
            "source_pages" => "83"
          })

        {:ok, _} =
          Playcode.Performances.put_cast(performance, [
            %{"actor_id" => actor.id, "role" => "Argan"}
          ])
      end

      TestFixtures.mark_complete!(play)
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      section = view |> element("#meta-performances") |> render()

      assert section =~ "1610"
      assert section =~ "Globe or Blackfriars · #{company.name} · teatro comercial"
      assert section =~ "[1] vol. 6, p. 83"
      assert section =~ "Poquelin, “Molière” (Argan)"
      assert section =~ "The play was hissed."
      assert has_element?(view, "#meta-performances dt", t("Performances"))
      assert has_element?(view, ~s(a[href="#meta-performances"]), t("Performances"))

      # The source is printed once, with its public note, however many performances cite it.
      assert length(String.split(section, "Copyright DICAT.")) == 2
    end
  end

  # Every text the TEI importer reads holds <emph> as <<…>> (CLAUDE.md), a performance's too.
  describe "the performances panel's italics" do
    test "print as italics, never as markers", %{conn: conn} do
      play = TestFixtures.play_fixture()

      {:ok, _} =
        Playcode.PlayContent.create_character(%{
          play_id: play.id,
          xml_id: "ARGAN",
          name: "<<Argan>>",
          actor: "Mr. <<Betterton>>"
        })

      TestFixtures.performance_fixture(play, %{
        "venue" => "<<Globe>>",
        "note" => "Hissed <<twice>>.",
        "cast_from_cast_list" => "true",
        "cast" => [%{"surname" => "<<Mlle>> du Parc", "role" => "<<Toinette>>"}]
      })

      TestFixtures.mark_complete!(play)
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      section = view |> element("#meta-performances") |> render()

      for word <- ["Globe", "twice", "Betterton", "Argan", "Mlle", "Toinette"] do
        assert section =~ "<em>#{word}</em>", word
      end

      refute section =~ "&lt;&lt;"
    end
  end

  describe "related plays" do
    # These used to refuse a visitor the link; the preview is staff's only now.
    test "a draft translation is linked from its original", %{conn: conn} do
      original =
        TestFixtures.play_fixture(%{"title" => "Original publicado", "is_complete" => true})

      draft =
        TestFixtures.play_fixture(%{
          "title" => "Traducción en curso",
          "parent_play_id" => original.id,
          "relationship_type" => "traduccion"
        })

      {:ok, view, _html} = live(conn, ~p"/plays/#{original.code}")
      assert has_element?(view, ~s(a[href="/plays/#{draft.code}"]), draft.title)
    end

    test "a draft original is linked from its translation", %{conn: conn} do
      draft = TestFixtures.play_fixture(%{"title" => "Original en curso"})

      translation =
        TestFixtures.play_fixture(%{
          "title" => "Traducción publicada",
          "parent_play_id" => draft.id,
          "relationship_type" => "traduccion",
          "is_complete" => true
        })

      {:ok, view, _html} = live(conn, ~p"/plays/#{translation.code}")
      assert has_element?(view, ~s(a[href="/plays/#{draft.code}"]), draft.title)
    end
  end

  describe "textual variants" do
    setup %{conn: conn} do
      play =
        tei(
          source_desc: """
          <listWit>
            <witness xml:id="H" n="H"><bibl type="manuscrito"><title>Manuscrito sin lugar ni fecha</title></bibl></witness>
            <witness xml:id="P3" n="P3"><bibl type="edicion_antigua"><title>Doce comedias</title><pubPlace>Madrid:</pubPlace><date>1653</date></bibl></witness>
            <witness xml:id="MP" n="MP"><bibl type="edicion_antigua"><title>Comedias</title><date>1735</date></bibl></witness>
          </listWit>
          """,
          body: """
          <div1 type="jornada" n="1"><head>Jornada I</head>
            <sp><speaker>FENISA</speaker>
              <l n="72">mucho la hermosura llama<app type="substantive" n="908"><lem wit="#H">llama<note>Corrección de <emph>Hartzenbusch</emph></note></lem><rdg wit="#P3">falta</rdg><rdg wit="#MP #X">infama</rdg><note>Por la rima.</note></app>,<note n="1" type="editor"><p>Glosa.</p></note></l>
              <l n="73">lovely<app n="909"><rdg wit="#BRA #JOW">lively</rdg><rdg/><rdg wit="#Dyce #POPE1">lowly</rdg><rdg wit="#">lonely</rdg></app> y más</l>
            </sp>
          </div1>
          """
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      for {siglum, editors, year} <- [
            {"H", "Hartzenbusch, J. E.", "1860"},
            {"BRA", "Bruster, Douglas; Rasmussen, Eric", "2009"},
            {"JOW", "Taylor, Gary; Jowett, John; Bourus, Terri", "2016"},
            {"Dyce", "Dyce, Alexander", "1831"},
            {"POPE1", nil, "1723"}
          ] do
        bibliography_fixture(play, %{
          "kind" => "modern_edition",
          "siglum" => siglum,
          "monogr_editors" => editors,
          "year_text" => year
        })
      end

      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      %{view: view, play: play}
    end

    defp squished(text), do: text |> String.replace(~r/\s+/u, " ") |> String.trim()

    defp variant_buttons(view) do
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(~s(button[aria-label^="#{t("Textual variant")}"]))
    end

    test "an asterisk after the word opens the readings, each witness with what it names",
         %{view: view} do
      doc = view |> render() |> LazyHTML.from_fragment()

      # The line reads as the edition's text; the asterisk is apart from the note's number,
      # and the note is still the first.
      assert doc |> LazyHTML.query("#play-tab-text") |> LazyHTML.text() |> squished() =~
               "mucho la hermosura llama*,1"

      assert has_element?(view, ~s(button[aria-label="#{t("Editor's note")} 1"]))

      [first, second] = view |> variant_buttons() |> LazyHTML.attribute("popovertarget")

      # The variants are numbered in their own sequence, apart from the notes'.
      assert view |> variant_buttons() |> LazyHTML.attribute("aria-label") ==
               [t("Textual variant") <> " 1", t("Textual variant") <> " 2"]

      # H is a witness with neither place nor date and a modern edition's siglum too: the
      # witness's empty name must not hide the edition's.
      readings = fn id ->
        doc |> LazyHTML.query("##{id} p") |> Enum.map(&squished(LazyHTML.text(&1)))
      end

      assert readings.(first) == [
               "H (Hartzenbusch, 1860) llama (Corrección de Hartzenbusch)",
               "P3 (Madrid, 1653) falta",
               "MP (1735) X infama",
               "Por la rima."
             ]

      # An empty <rdg/> (a damaged entry, kept as written) prints no empty paragraph.
      assert readings.(second) == [
               "BRA (Bruster & Rasmussen, 2009) JOW (Taylor et al., 2016) lively",
               "Dyce (1831) POPE1 (1723) lowly",
               "lonely"
             ]
    end

    test "the Variants switch hides the asterisks, and the Notes view lists notes only",
         %{conn: conn, view: view} do
      assert has_element?(view, "label", t("Variants"))
      assert has_element?(view, ~s(#play-tab-text [data-variants="on"]))

      render_click(view, "toggle_variants")
      assert has_element?(view, ~s(#play-tab-text [data-variants="off"]))

      view |> element("#play-sections-panel button", t("Notes")) |> render_click()

      assert view
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#play-tab-notes li")
             |> Enum.count() == 1

      # A play with no variants has no switch.
      plain =
        tei(
          body: ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="1">uno</l></sp></div1>)
        )
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, plain_view, _html} = live(conn, ~p"/plays/#{plain.code}")
      refute has_element?(plain_view, "label", t("Variants"))
    end
  end

  # Question 63: the words an <rs> tags (229 in EMOTHE0551) carry its kind's name, and a
  # switch, off at first, underlines them.
  # Questions 45, 52, 62 and 65: two switches that highlight the shared lines and the stage
  # directions, each with arrows that step through them. What the arrows do is site.js's
  # (test/js/stepper.test.mjs); here, the markup they work on.
  describe "the highlight switches" do
    @shared """
    <div1 type="acto" n="1"><head>Acto I</head>
      <sp><speaker>ANA</speaker><l n="1" part="I">¿Quién va?</l></sp>
      <sp><speaker>BLAS</speaker><l part="M">Yo.</l></sp>
      <sp><speaker>ANA</speaker><l part="F">¿Tan tarde?</l></sp>
      <stage>Vase.</stage>
      <sp><speaker>BLAS</speaker><l n="2"><stage>(Aparte.)</stage>Ya es hora.</l></sp>
    </div1>
    """

    defp shown(body) do
      [body: body] |> tei() |> import_tei!() |> TestFixtures.mark_complete!()
    end

    test "shade the shared lines' parts and step through them", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/plays/#{shown(@shared).code}")

      refute has_element?(view, "label", "Split verses")
      assert has_element?(view, "label", t("Shared lines"))
      assert has_element?(view, ~s(#play-tab-text [data-shared="off"]))
      refute has_element?(view, "#step-shared")

      render_click(view, "toggle_shared_lines")

      assert has_element?(view, ~s(#play-tab-text [data-shared="on"]))

      for part <- ~w(I M F),
          do: assert(has_element?(view, ~s(#play-tab-text [data-part="#{part}"])))

      for label <- ["First part", "Middle part", "Last part"],
          do: assert(has_element?(view, "#shared-legend li", t(label)))

      assert has_element?(view, ~s(#step-shared button[aria-label="#{t("Next shared line")}"]))

      assert has_element?(
               view,
               ~s(#step-shared button[aria-label="#{t("Previous shared line")}"])
             )

      # The count shows; a live region says it with the words landed on (site.js).
      assert has_element?(view, ~s(#step-shared .sr-only[data-step-said][aria-live="polite"]))
      refute has_element?(view, "#step-shared [data-step-count][aria-live]")

      # Another switch re-renders the text: the shading stays, and the stepper's element
      # changes with it, so its hook re-counts and puts the outline back.
      switches = fn ->
        view
        |> element("#step-shared")
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.attribute("data-switches")
      end

      before = switches.()
      render_click(view, "toggle_line_numbers")
      assert has_element?(view, ~s(#play-tab-text [data-shared="on"]))
      refute switches.() == before
    end

    test "highlight the stage directions, a line's own among them, and step through them",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/plays/#{shown(@shared).code}")

      refute has_element?(view, "#step-sd")
      render_click(view, "toggle_stage_highlight")

      assert has_element?(view, ~s(#play-tab-text [data-sd-mark="on"]))
      assert has_element?(view, "#play-tab-text [data-sd]", "Vase.")
      assert has_element?(view, "#play-tab-text [data-sd]", "(Aparte.)")

      assert has_element?(
               view,
               ~s(#step-sd button[aria-label="#{t("Next stage direction")}"])
             )

      # The switch that hides them stays; the highlight's is named apart from it.
      assert has_element?(view, "label", t("Stage directions"))

      assert has_element?(
               view,
               ~s(#sd-highlight-switch[aria-label="#{t("Highlight stage directions")}"])
             )
    end

    test "are not offered for what a play does not have", %{conn: conn} do
      body =
        ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">En Castilla</l></sp></div1>)

      {:ok, view, _html} = live(conn, ~p"/plays/#{shown(body).code}")

      refute has_element?(view, "label", t("Shared lines"))
      refute has_element?(view, "h3", t("Highlight"))

      body =
        ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">En Castilla</l></sp><stage>Vase.</stage></div1>)

      {:ok, view, _html} = live(conn, ~p"/plays/#{shown(body).code}")

      refute has_element?(view, "label", t("Shared lines"))
      assert has_element?(view, "h3", t("Highlight"))
    end

    # The statistics tab draws the static site's four parts (2026-11-12), which carry no
    # shared-lines card; the test now holds that the old name does not come back.
    test "the statistics never call them split verses", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/plays/#{shown(@shared).code}")

      html = render_click(view, "switch_tab", %{"tab" => "statistics"})

      assert has_element?(view, "#play-tab-statistics #tiles")
      refute html =~ "Split Verses"
    end
  end

  describe "tagged names" do
    test "are underlined while the switch is on, each named by its kind", %{conn: conn} do
      body = """
      <div1 type="acto" n="1"><head>ACT I</head>
        <sp><speaker>ANA</speaker>
          <l n="1">Como <rs n="5163" type="mitologia_antroponimo">Adonis</rs> en <rs type="toponimo_accion">Castilla</rs></l>
          <l n="2"><stage>(Coge <rs type="atrezzo">la adarga</rs>.)</stage> ¡Vamos!</l>
        </sp>
      </div1>
      """

      play = [body: body] |> tei() |> import_tei!() |> TestFixtures.mark_complete!()
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      assert has_element?(view, "label", t("Tagged names"))
      assert has_element?(view, ~s(#play-tab-text [data-rs="off"]))

      tags =
        view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query("#play-tab-text span.rs")

      assert Enum.map(tags, &LazyHTML.text/1) == ["Adonis", "Castilla", "la adarga"]

      assert LazyHTML.attribute(tags, "title") ==
               [t("Mythological figure"), t("Place of the action"), t("Props")]

      render_click(view, "toggle_rs")
      assert has_element?(view, ~s(#play-tab-text [data-rs="on"]))
    end

    # Hamlet and Friar Bacon tag words inside their notes too.
    test "in a note alone bring the switch", %{conn: conn} do
      play =
        [
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">Las cuestas<note n="1" type="editor"><p>Las de <rs type="toponimo_aludido">Toledo</rs>.</p></note></l></sp></div1>)
        ]
        |> tei()
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      assert has_element?(view, "label", t("Tagged names"))
    end

    test "have no switch in a play with none", %{conn: conn} do
      play =
        [
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">En Castilla</l></sp></div1>)
        ]
        |> tei()
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      refute has_element?(view, "label", t("Tagged names"))
    end
  end

  describe "Hamlet's Folio passages" do
    @folio_open ~s(<code>&lt;span class="folio"&gt;</code>)
    @folio_close ~s(<code>&lt;/span&gt;</code>)
    @f ~s(<code>&lt;sup&gt;</code>F<code>&lt;/sup&gt;</code>)

    # A passage in a line, a line all the Folio's, and a passage that opens at a speaker
    # label and closes at the end of the speech, so the whole speech is the Folio's.
    @folio_body """
    <div1 type="acto" n="1"><head>ACT I</head>
      <sp><speaker>HAMLET</speaker>
        <l n="316">O God, #{@folio_open}#{@f}O#{@f}#{@folio_close} God,</l>
        <l n="481">#{@folio_open}#{@f}For he himself is subject to his birth:#{@f}#{@folio_close}</l>
      </sp>
      <sp><speaker>#{@folio_open}#{@f}guildenstern#{@folio_close}</speaker>
        <p>#{@folio_open}Prison, my lord?#{@f}#{@folio_close}</p>
      </sp>
    </div1>
    """

    setup %{conn: conn} do
      play = [body: @folio_body] |> tei() |> import_tei!() |> TestFixtures.mark_complete!()
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      %{play: play, view: view}
    end

    test "are hidden until the switch shows them, in grey between their F's", %{view: view} do
      assert has_element?(view, "label", t("Folio interpolations"))
      assert has_element?(view, ~s(#play-tab-text [data-folio="off"]))

      text = view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query("#play-tab-text")

      assert text |> LazyHTML.query("sup.folio") |> Enum.map(&LazyHTML.text/1) == ~w(F F F F F F)

      assert text |> LazyHTML.query("span.folio") |> Enum.map(&LazyHTML.text/1) |> Enum.take(1) ==
               ["O"]

      # The line all the Folio's, and the speech all the Folio's, go with their words.
      assert text |> LazyHTML.query(".verse-line.folio") |> Enum.count() == 1
      assert text |> LazyHTML.query(".speech.folio") |> Enum.count() == 1

      render_click(view, "toggle_folio")
      assert has_element?(view, ~s(#play-tab-text [data-folio="on"]))
    end

    test "is not governed by Show variant readings", %{conn: conn, play: play} do
      {:ok, play} = Playcode.Catalogue.update_play(play, %{show_variants: false})
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")
      assert has_element?(view, "label", t("Folio interpolations"))
    end

    # Each kind of element that can be the Folio's wholly goes with its words: the class is
    # how the stylesheet finds it, and a speech or group with one Folio line and one other
    # keeps its wrapper.
    test "a stage direction, a paragraph, a line group and a speaker label that are all the Folio's go",
         %{conn: conn} do
      body = """
      <div1 type="acto" n="1"><head>ACT I</head>
        <stage type="entrance">#{@folio_open}#{@f}Sound a Flourish.#{@f}#{@folio_close}</stage>
        <sp><speaker>HAMLET</speaker>
          <p n="1">#{@folio_open}#{@f}Denmark’s a prison.#{@f}#{@folio_close}</p>
          <lg>
            <l n="2">#{@folio_open}#{@f}One line,#{@f}#{@folio_close}</l>
            <l n="3">#{@folio_open}#{@f}and two.#{@f}#{@folio_close}</l>
          </lg>
          <lg>
            <l n="4">#{@folio_open}#{@f}A line#{@f}#{@folio_close} the Quarto has too.</l>
            <l n="5">#{@folio_open}#{@f}and two.#{@f}#{@folio_close}</l>
          </lg>
        </sp>
        <sp><speaker>#{@folio_open}#{@f}guildenstern#{@f}#{@folio_close}</speaker>
          <p n="6">My lord?</p>
        </sp>
        <sp><speaker>CLAUDIUS</speaker>
          <p n="7">#{@folio_open}#{@f}Only the Folio has this.#{@f}#{@folio_close}</p>
        </sp>
      </div1>
      """

      play = [body: body] |> tei() |> import_tei!() |> TestFixtures.mark_complete!()
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      text = view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query("#play-tab-text")

      folio_words = fn selector ->
        text |> LazyHTML.query(selector) |> Enum.map(&LazyHTML.text/1)
      end

      assert [flourish] = folio_words.(".stage-direction.folio")
      assert flourish =~ "Flourish"

      assert [prison, only] = folio_words.(".text-justify.folio")
      assert prison =~ "prison" and only =~ "Only the Folio"

      assert [group] = folio_words.(".line-group.folio")
      assert group =~ "One line," and group =~ "and two."
      assert folio_words.(".line-group") |> length() == 2

      assert [speaker] = folio_words.(".speaker.folio")
      assert speaker =~ "guildenstern"

      # No speech is the Folio's alone: Hamlet's has a line the Quarto shares, the second
      # speaker's paragraph is not the Folio's, and Claudius's only paragraph is, but his
      # name is not.
      assert folio_words.(".speech.folio") == []
    end

    test "a label that is the Folio's goes alone when the Quarto's words follow it", %{conn: conn} do
      body = """
      <div1 type="acto" n="5">
        <sp><speaker>#{@folio_open}#{@f}2 clown#{@folio_close}</speaker>
          <p n="3224">#{@folio_open}What, art a heathen?#{@f}#{@folio_close} I’ll put another question to thee.</p>
        </sp>
      </div1>
      """

      play = [body: body] |> tei() |> import_tei!() |> TestFixtures.mark_complete!()
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      # Off: the label goes and the speech stays, with the Quarto's words in it.
      assert has_element?(view, ~s(#play-tab-text [data-folio="off"]))
      assert has_element?(view, ".speaker.folio", "2 clown")
      refute has_element?(view, ".speech.folio")
      assert has_element?(view, ".speech", "I’ll put another question to thee.")

      # On: nothing is hidden, so both show.
      render_click(view, "toggle_folio")
      assert has_element?(view, ~s(#play-tab-text [data-folio="on"]))
      assert has_element?(view, ".speaker", "2 clown")
      assert has_element?(view, ".speech span.folio", "What, art a heathen?")
    end

    test "a note inside a passage sits inside the part that is hidden, one outside it does not",
         %{conn: conn} do
      body = """
      <div1 type="acto" n="1">
        <sp><speaker>HAMLET</speaker>
          <l n="316">O God, #{@folio_open}#{@f}O<note n="1" type="editor"><p>An oath.</p></note> hear#{@f}#{@folio_close} God,<note n="2" type="editor"><p>Plain.</p></note></l>
        </sp>
      </div1>
      """

      play = [body: body] |> tei() |> import_tei!() |> TestFixtures.mark_complete!()
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      note = fn n -> ~s(button[aria-label="#{t("Editor's note")} #{n}"]) end

      assert has_element?(view, ~s(#play-tab-text [data-folio="off"]))
      assert has_element?(view, "span.folio #{note.(1)}")
      assert has_element?(view, note.(2))
      refute has_element?(view, "span.folio #{note.(2)}")
    end

    # Hamlet v. 2632, a passage inside an inline stage direction.
    test "with the stage directions hidden, the F's of a passage inside one go with it",
         %{conn: conn} do
      body = """
      <div1 type="acto" n="4"><sp><speaker>hamlet</speaker>
        <p n="2631">Safely stowed. <stage type="delivery_">[Calling within#{@folio_open}#{@f} “Hamlet, Lord Hamlet!”#{@f}#{@folio_close}]</stage> But soft.</p>
      </sp></div1>
      """

      play = [body: body] |> tei() |> import_tei!() |> TestFixtures.mark_complete!()
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      f_labels = fn ->
        view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query("sup.folio")
      end

      assert Enum.count(f_labels.()) == 2

      render_click(view, "toggle_stage_directions")
      assert Enum.count(f_labels.()) == 0
      refute render(view) =~ "Calling within"
    end

    test "a passage in a scene shows the switch", %{conn: conn} do
      body = """
      <div1 type="acto" n="1"><head>ACT I</head>
        <div2 type="escena" n="1"><head>Scene 1</head>
          <sp><speaker>HAMLET</speaker><l n="1">O God, #{@folio_open}#{@f}O#{@f}#{@folio_close} God,</l></sp>
        </div2>
      </div1>
      """

      play = [body: body] |> tei() |> import_tei!() |> TestFixtures.mark_complete!()
      {:ok, view, _html} = live(conn, ~p"/plays/#{play.code}")

      assert has_element?(view, "label", t("Folio interpolations"))
    end

    test "a play with no Folio passage has no switch", %{conn: conn} do
      plain =
        [body: ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="1">uno</l></sp></div1>)]
        |> tei()
        |> import_tei!()
        |> TestFixtures.mark_complete!()

      {:ok, plain_view, _html} = live(conn, ~p"/plays/#{plain.code}")
      refute has_element?(plain_view, "label", t("Folio interpolations"))
    end
  end
end
