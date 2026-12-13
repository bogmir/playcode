defmodule PlaycodeWeb.Admin.PlayDetailLiveTest do
  use PlaycodeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Playcode.TestFixtures
  import Playcode.ImportHelpers

  setup %{conn: conn} do
    %{conn: log_in_user(conn, user_fixture(role: :researcher)), play: play_fixture()}
  end

  # Importing a premarked Word file moved to its own page, with a preview:
  # play_text_live_test.exs.

  # The status used to be a Draft/Complete pair of pressed buttons; the overview now says who
  # sees the play, with the one button that changes it.
  # It used to check Playcode's own catalogue too; the published site is the catalogue now,
  # and which plays it takes is static_site_catalogue_test.exs's.
  test "a play without a text offers its TEI file alone, and names no form", %{conn: conn} do
    play = play_without_text_fixture()
    {:ok, view, html} = live(conn, ~p"/admin/plays/#{play.id}")
    assert has_element?(view, ~s(a[href="/admin/plays/#{play.id}/export/tei"]))

    for format <- ~w(html pdf epub),
        do: refute(has_element?(view, ~s(a[href="/admin/plays/#{play.id}/export/#{format}"])))

    refute html =~ t("Prose")
  end

  test "marking a play complete, and back to draft", %{conn: conn, play: play} do
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")
    assert has_element?(lv, "#play-state", t("Draft"))

    assert has_element?(lv, "#play-state", t("Not published"))
    assert has_element?(lv, "#play-state", t("Only the team sees it."))

    assert lv |> element("#play-state button", t("Mark as complete")) |> render_click() =~
             t("Marked as complete.")

    assert has_element?(lv, "#play-state", t("Complete"))

    assert lv |> element("#play-state button", t("Back to draft")) |> render_click() =~
             t("Marked as draft.")

    assert has_element?(lv, "#play-state", t("Draft"))
  end

  test "names the play once, its downloads and actions in words", %{conn: conn, play: play} do
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "h1", play.title)
    assert has_element?(lv, "main p", play.code)

    for format <- ~w(tei html pdf epub),
        do:
          assert(
            has_element?(
              lv,
              "[role=group][aria-label='#{t("Download")}'] a[href='/admin/plays/#{play.id}/export/#{format}']",
              String.upcase(format)
            )
          )

    assert has_element?(lv, "button", t("Validate TEI-XML"))
    assert has_element?(lv, "a[href='/admin/plays/#{play.id}/edit']", t("Edit metadata"))
    refute has_element?(lv, "main a[href='/plays/#{play.code}']")
  end

  test "counts the play's parts, each a link to its section", %{conn: conn, play: play} do
    performance_fixture(play)
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "#play-counts a[href='/admin/plays/#{play.id}/performances']", "1")
    assert has_element?(lv, "#play-counts a[href='/admin/plays/#{play.id}/witnesses']", t("add"))
  end

  test "the status message fades by itself; an error stays until it is dismissed",
       %{conn: conn, play: play} do
    # LiveViewTest cannot run the browser timer, so this pins the one thing the server
    # controls: only an info flash carries the hook that dismisses it.
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")
    refute has_element?(lv, "#flash-info")

    lv |> element("#play-state button", t("Mark as complete")) |> render_click()
    assert has_element?(lv, "#flash-info[phx-hook=AutoDismiss]", t("Marked as complete."))

    error =
      render_component(&PlaycodeWeb.CoreComponents.flash/1,
        kind: :error,
        flash: %{"error" => "Failed"}
      )

    assert error =~ "Failed"
    refute error =~ "AutoDismiss"
  end

  # The file's revision history (revisionDesc), for the people making the edition: readers
  # see none of it.
  test "the play's page says who revised its file and when", %{conn: conn} do
    play =
      import_tei!(
        tei(
          revision_desc: """
          <change><date>2021</date> <persName>Muñoz Pons, Carlos</persName>
            <persName>Tronch Pérez, Jesús</persName> Revisión de la obra en formato <emph>TEI-XML</emph></change>
          <change><note>Con correcciones a cargo de Guillermo Carrascón.</note><date>2025</date></change>
          """
        )
      )

    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(
             lv,
             "#revisions li",
             "2021 · Muñoz Pons, Carlos; Tronch Pérez, Jesús · Revisión de la obra en formato TEI-XML"
           )

    assert has_element?(
             lv,
             "#revisions li",
             "2025 · Con correcciones a cargo de Guillermo Carrascón."
           )
  end

  test "names the top divisions as the play does", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="jornada" n="1"><head>Jornada primera</head>
            <sp who="#a"><speaker>A</speaker><l n="1">Uno</l></sp></div1>
          <div1 type="jornada" n="2"><head>Jornada segunda</head>
            <sp who="#a"><speaker>A</speaker><l n="2">Dos</l></sp></div1>
          """
        )
      )

    Playcode.Statistics.recompute(play.id)
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "#play-counts a", String.downcase(t("Jornadas")))
  end

  # The Great Semiramis showed "4 actos" for a prologue and three acts.
  test "counts acts apart from a prologue or epilogue and from the paratexts", %{conn: conn} do
    play =
      import_tei!(
        tei(
          front: ~s(<div type="dedicatoria"><p>Al lector</p></div>),
          body: """
          <div1 type="prologo"><head>Prologue</head>
            <sp who="#a"><speaker>A</speaker><l n="1">Cero</l></sp></div1>
          <div1 type="acto" n="1"><head>Acto primero</head>
            <sp who="#a"><speaker>A</speaker><l n="2">Uno</l></sp></div1>
          <div1 type="acto" n="2"><head>Acto segundo</head>
            <sp who="#a"><speaker>A</speaker><l n="3">Dos</l></sp></div1>
          <div1 type="acto" n="3"><head>Acto tercero</head>
            <sp who="#a"><speaker>A</speaker><l n="4">Tres</l></sp></div1>
          <div1 type="epilogue"><head>Epilogue</head>
            <sp who="#a"><speaker>A</speaker><l n="5">Fin</l></sp></div1>
          """
        )
      )

    Playcode.Statistics.recompute(play.id)
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "#play-acts", "3")
    refute has_element?(lv, "#play-acts", "4")
    assert has_element?(lv, "#play-acts", n("%{count} prologue", "%{count} prologues", 1))
    assert has_element?(lv, "#play-acts", n("%{count} epilogue", "%{count} epilogues", 1))
    assert has_element?(lv, "#play-acts", n("%{count} paratext", "%{count} paratexts", 1))
    assert has_element?(lv, "nav a[aria-current]", t("Overview"))
  end

  test "a text not parted into acts has no acts to add", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="play"><sp who="#a"><speaker>A</speaker><l n="1">Uno</l></sp></div1>)
        )
      )

    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "#play-acts", n("%{count} other part", "%{count} other parts", 1))
    refute has_element?(lv, "#play-acts", t("add"))
  end

  test "the structure gives each act its verses, its scenes' included", %{conn: conn} do
    play = import_tei!(tei(body: mixed_play()))
    Playcode.Statistics.recompute(play.id)
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "li", "Acto I · " <> n("%{count} verse", "%{count} verses", 2))
    assert has_element?(lv, "li", "Acto II · " <> n("%{count} verse", "%{count} verses", 1))
  end

  # A play in prose used to open with "0 verses · add" and give each act "· 0 verses".
  test "a play in prose is counted in speeches", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <sp who="#a"><speaker>A</speaker><p>Buenos días.</p></sp>
            <sp who="#b"><speaker>B</speaker><p>Buenas tardes.</p></sp></div1>
          """
        )
      )

    Playcode.Statistics.recompute(play.id)
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "#play-counts a", t("speeches"))
    refute has_element?(lv, "#play-counts a", t("verses"))
    assert has_element?(lv, "li", "Acto I · " <> n("%{count} speech", "%{count} speeches", 2))
    refute has_element?(lv, "li", n("%{count} verse", "%{count} verses", 0))
  end

  test "a play without a text invites adding one from Word", %{conn: conn} do
    play = play_without_text_fixture()
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "#play-counts a[href='/admin/plays/#{play.id}/text']", t("No text"))
    assert has_element?(lv, "#play-counts a[href='/admin/plays/#{play.id}/text']", t("add"))
  end

  # The text is added from Word, not verse by verse: a count of none is not an invitation.
  test "a text with none of what its form counts offers nothing to add", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <sp who="#a"><speaker>A</speaker><p>Buenos días.</p></sp></div1>
          """
        )
      )

    {:ok, play} = Playcode.Catalogue.update_play(play, %{form: "verse"})
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    text_tile = "#play-counts a:first-child"
    assert has_element?(lv, text_tile, t("verses"))
    refute has_element?(lv, text_tile, t("add"))
  end

  test "a play in verse and prose gives its verses, and its speeches under them",
       %{conn: conn} do
    play = import_tei!(tei(body: mixed_play()))
    Playcode.Statistics.recompute(play.id)
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "#play-counts a", t("verses"))
    assert has_element?(lv, "#play-counts a", n("%{count} speech", "%{count} speeches", 4))

    assert has_element?(
             lv,
             "li",
             "Acto I · " <>
               n("%{count} verse", "%{count} verses", 2) <>
               " · " <> n("%{count} speech", "%{count} speeches", 3)
           )
  end

  test "a play in prose with occasional verse gives its speeches, and its verses under them",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <sp who="#a"><speaker>A</speaker><p>#{String.duplicate("Buenos días, señora mía. ", 20)}</p></sp>
            <sp who="#b"><speaker>B</speaker><l n="1">Hola.</l></sp></div1>
          """
        )
      )

    Playcode.Statistics.recompute(play.id)
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "#play-counts a", t("speeches"))
    assert has_element?(lv, "#play-counts a", n("%{count} verse", "%{count} verses", 1))

    assert has_element?(
             lv,
             "li",
             "Acto I · " <>
               n("%{count} speech", "%{count} speeches", 2) <>
               " · " <> n("%{count} verse", "%{count} verses", 1)
           )
  end

  test "the structure prints a heading's italics as italics, not as markers", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="act" n="1"><head>Acto de <emph>La Celestina</emph></head>
            <sp who="#a"><speaker>A</speaker><l n="1">Uno</l></sp></div1>
          """
        )
      )

    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "li em", "La Celestina")
    refute render(lv) =~ "&lt;&lt;La Celestina"
  end

  test "the structure names an act with no heading by its kind and number", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="act" n="2">
            <sp who="#a"><speaker>A</speaker><l n="1">Uno</l></sp></div1>
          """
        )
      )

    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "li", t("Act") <> " 2")
  end

  test "folds the licence with the project's texts", %{conn: conn} do
    play = play_fixture(%{"licence_text" => "CC BY-NC 4.0", "funder" => "Ministerio"})
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "details", "CC BY-NC 4.0")
  end

  describe "the work relationship" do
    setup do
      original =
        play_fixture(%{
          "title" => "El burlador de Sevilla",
          "code" => "EMOTHE0201_Burlador",
          "author_name" => "Tirso de Molina"
        })

      kin = fn title, kind, language ->
        play_fixture(%{
          "title" => title,
          "title_sort" => title,
          "parent_play_id" => original.id,
          "relationship_type" => kind,
          "language" => language
        })
      end

      %{
        original: original,
        abuseur: kin.("L'abuseur de Sevilla", "traduccion", "fr"),
        trickster: kin.("Trickster of Seville", "traduccion", "en"),
        adaptation: kin.("A burlador adapted", "adaptacion", "es")
      }
    end

    defp family(lv),
      do:
        lv
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#work-relationship details li a")
        |> Enum.map(&LazyHTML.text/1)
        |> Enum.map(&String.trim/1)

    test "a translation names its original first, then folds the rest of its family",
         %{conn: conn, abuseur: abuseur, original: original} do
      {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{abuseur.id}")

      assert has_element?(lv, "#work-relationship .badge", t("Translation"))
      assert has_element?(lv, "#work-relationship", t("into French"))

      assert has_element?(
               lv,
               "#work-relationship a[href='/admin/plays/#{original.id}']",
               "El burlador de Sevilla"
             )

      assert has_element?(lv, "#work-relationship", "Tirso de Molina")

      assert has_element?(
               lv,
               "#work-relationship summary",
               t("The rest of its family (%{count})", count: 2)
             )

      assert family(lv) == ["Trickster of Seville", "A burlador adapted"]
    end

    test "a play in its original's language is not said to go into it",
         %{conn: conn, adaptation: adaptation} do
      {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{adaptation.id}")

      assert has_element?(lv, "#work-relationship", t("Adaptation"))
      refute has_element?(lv, "#work-relationship", t("into Spanish"))
    end

    test "an original counts its derived plays by kind and lists them by kind, then language",
         %{conn: conn, original: original} do
      {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{original.id}")

      kinds =
        n("%{count} translation", "%{count} translations", 2) <>
          " · " <> n("%{count} adaptation", "%{count} adaptations", 1)

      assert has_element?(
               lv,
               "#work-relationship",
               n(
                 "Original of %{count} play: %{kinds}.",
                 "Original of %{count} plays: %{kinds}.",
                 3,
                 kinds: kinds
               )
             )

      assert family(lv) == ["Trickster of Seville", "L'abuseur de Sevilla", "A burlador adapted"]
    end
  end

  test "archiving is the last thing on the overview, and sends the user to the list",
       %{conn: conn, play: play} do
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")

    assert has_element?(lv, "main button[data-confirm]", t("Archive play"))

    lv |> element("button", t("Archive play")) |> render_click()
    assert_redirect(lv, ~p"/admin/plays")
    assert Playcode.Catalogue.get_play!(play.id, include_deleted: true).deleted_at
  end
end
