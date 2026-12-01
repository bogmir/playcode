defmodule PlaycodeWeb.Admin.PlayFormLiveTest do
  # form/3 fails when a field is missing from the page, so every test here also checks
  # that the inputs it fills are really on the form.
  use PlaycodeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Playcode.TestFixtures

  import Playcode.ImportHelpers,
    only: [
      export_tei: 1,
      manual_numbering: 0,
      xml_lines: 2,
      import_tei!: 1,
      tei: 1,
      write_tmp!: 1,
      xml_apps: 1,
      xml_elements: 3,
      xml_texts: 2,
      xml_texts: 3
    ]

  alias Playcode.Catalogue
  alias Playcode.Catalogue.Play

  # Most tests type a code, which only an admin may; a researcher's form is in "a play's code".
  setup %{conn: conn} do
    %{conn: log_in_user(conn, admin_fixture())}
  end

  defp error(msg), do: Gettext.dgettext(PlaycodeWeb.Gettext, "errors", msg)

  defp save(view, fields), do: view |> form("#play-form", play: fields) |> render_submit()

  test "the form of a play without a text is automatic, with none to name", %{conn: conn} do
    play = play_without_text_fixture()
    {:ok, _view, html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
    assert html =~ t("Automatic (no text)")
  end

  test "the attribution options carry no English gloss", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

    assert has_element?(view, "option", "Fiable")
    refute render(view) =~ "(reliable)"
  end

  describe "the form's layout" do
    test "every field sits in a named section, each reached from a row of links at the top",
         %{conn: conn} do
      play = play_fixture()
      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
      page = view |> render() |> LazyHTML.from_fragment()

      links = LazyHTML.query(page, "nav[aria-label='#{t("Form sections")}'] a")
      assert Enum.count(links) >= 8

      for {"#" <> id, name} <- Enum.zip(LazyHTML.attribute(links, "href"), texts(links)) do
        assert {id, has_element?(view, "section##{id} h2", name)} == {id, true}
      end

      fields = "input:not([type=hidden]), select, textarea"
      in_sections = page |> LazyHTML.query("#play-form section :is(#{fields})") |> Enum.count()
      assert page |> LazyHTML.query("#play-form :is(#{fields})") |> Enum.count() == in_sections
    end

    test "the save bar says when there are unsaved changes, and stops when they are undone",
         %{conn: conn} do
      play = play_fixture(%{"title" => "Bar"})
      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
      refute has_element?(view, "#save-bar", t("Unsaved changes"))

      view |> form("#play-form", play: %{"title" => "Barra"}) |> render_change()
      assert has_element?(view, "#save-bar", t("Unsaved changes"))

      view |> form("#play-form", play: %{"title" => "Bar"}) |> render_change()
      refute has_element?(view, "#save-bar", t("Unsaved changes"))
    end

    test "the buttons beside a label say in words what they do", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

      assert has_element?(view, "#play-form button", t("Copy from Title"))
      assert has_element?(view, "#play-form button", t("Copy from Author Name"))
    end
  end

  defp texts(nodes), do: Enum.map(nodes, &(&1 |> LazyHTML.text() |> String.trim()))

  # What an admin types in the code's three fields to give a play `code`.
  defp code_fields(code) do
    {:ok, parts} = Play.split_code(code)
    %{"library" => parts.library, "number" => "#{parts.number}", "slug" => parts.slug || ""}
  end

  defp new_code, do: "EMOTHE#{100_000 + System.unique_integer([:positive])}"

  defp code_shown(view),
    do:
      view
      |> element("#play-code")
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.text()
      |> String.trim()

  test "a new play is saved and opens on its detail page", %{conn: conn} do
    code = new_code() <> "_Bdd"
    {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

    save(
      view,
      Map.merge(%{"title" => "BDD Play", "author_name" => "Behavior Author"}, code_fields(code))
    )

    created = Catalogue.get_play_by_code!(code)
    assert created.author_name == "Behavior Author"
    assert_redirect(view, ~p"/admin/plays/#{created.id}")
  end

  # A code is its library (EMOTHE, which was CTCE, or ARTELOPE's AL), the play's number in
  # it (FileMaker's title id for EMOTHE) and a name read from the title.
  describe "a new play's code" do
    test "takes the next number in its library", %{conn: conn} do
      play_fixture(%{"code" => "EMOTHE0807_LeCid1637"})
      play_fixture(%{"code" => "AL2000_LaEstrellaDeSevilla"})
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

      assert has_element?(view, "#play-form input[name='play[number]'][value='0808']")
      assert code_shown(view) == "EMOTHE0808"

      view
      |> form("#play-form", play: %{"library" => "AL"})
      |> render_change(%{"_target" => ["play", "library"]})

      assert has_element?(view, "#play-form input[name='play[number]'][value='2001']")
      assert code_shown(view) == "AL2001"
    end

    test "is named from the title until the name is typed", %{conn: conn} do
      play_fixture(%{"code" => "EMOTHE0807_LeCid1637"})
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

      view |> form("#play-form", play: %{"title" => "I Suppositi, 1551"}) |> render_change()
      assert code_shown(view) == "EMOTHE0808_ISuppositi1551"

      # The name is the researcher's only when typed in its own field, which the browser
      # names as the change's target.
      view
      |> form("#play-form", play: %{"slug" => "Suppositi"})
      |> render_change(%{"_target" => ["play", "slug"]})

      view |> form("#play-form", play: %{"title" => "I Suppositi, 1553"}) |> render_change()
      assert code_shown(view) == "EMOTHE0808_Suppositi"
    end

    # Typing fast, the browser sends a title with a name the server generated a few keys
    # earlier, before the newer one reached the page.
    test "follows the title while a reply is still on its way", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")
      title_change = %{"_target" => ["play", "title"]}

      for {title, name} <- [{"O", ""}, {"On", ""}, {"One", "O"}, {"One nice", "On"}] do
        view
        |> form("#play-form", play: %{"title" => title, "slug" => name})
        |> render_change(title_change)
      end

      assert code_shown(view) =~ ~r/_OneNice$/
    end

    test "offers the TEST library, which an admin uses to try things out", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

      assert has_element?(view, "#play-form select[name='play[library]'] option[value='TEST']")
    end

    test "with a name that cannot name a folder is refused", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

      html = save(view, Map.put(code_fields(new_code()), "slug", "Con espacio"))

      assert html =~ error("has invalid format")
    end

    test "whose number another play holds is refused, beside the code", %{conn: conn} do
      play_fixture(%{"code" => "EMOTHE0807_LeCid1637"})
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

      save(view, %{"title" => "Sda", "library" => "EMOTHE", "number" => "807", "slug" => "Sda"})

      assert has_element?(view, "#code-card", error("has already been taken"))
      assert Catalogue.list_plays(search: "Sda") == []
    end
  end

  # A play's code is its number among FileMaker's titles and, once published, its address:
  # a researcher takes the next one and keeps it.
  describe "a researcher" do
    setup %{conn: conn} do
      %{conn: log_in_user(conn, user_fixture(role: :researcher))}
    end

    test "names a new play, which takes the next EMOTHE number whatever the form sends",
         %{conn: conn} do
      play_fixture(%{"code" => "EMOTHE0807_LeCid1637"})
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

      refute has_element?(view, "#play-form select[name='play[library]']")
      refute has_element?(view, "#play-form input[name='play[number]']")

      view
      |> form("#play-form", play: %{"title" => "Sémiramis", "slug" => "Semiramis"})
      |> render_submit(%{"play" => %{"library" => "AL", "number" => "500"}})

      assert Catalogue.get_play_by_code!("EMOTHE0808_Semiramis").title == "Sémiramis"
    end

    test "is not offered an admin's TEST play as the original", %{conn: conn} do
      n = System.unique_integer([:positive])
      play_fixture(%{"code" => "EMOTHE#{n}_Gismonda", "title" => "Gismonda real"})
      play_fixture(%{"code" => "TEST#{n}_Gismonda", "title" => "Gismonda prueba"})
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

      html =
        view
        |> element("input[name='parent_play_search']")
        |> render_change(%{"parent_play_search" => "Gismonda"})

      assert html =~ "Gismonda real"
      refute html =~ "Gismonda prueba"
    end

    test "keeps a play's code when saving it, whatever the form sends", %{conn: conn} do
      play = play_fixture()
      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

      refute has_element?(view, "#play-form input[name='play[slug]']")
      assert code_shown(view) == play.code

      view
      |> form("#play-form", play: %{"title" => "Guardada"})
      |> render_submit(%{"play" => %{"library" => "AL", "number" => "500", "slug" => "Otra"}})

      assert %{code: code, title: "Guardada"} = Catalogue.get_play!(play.id)
      assert code == play.code
    end
  end

  test "an admin changes a draft's code", %{conn: conn} do
    play = play_fixture()
    code = new_code() <> "_Nueva"
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    save(view, code_fields(code))

    assert Catalogue.get_play!(play.id).code == code
  end

  # The header FileMaker writes into every file, with today's funding project first
  # (EMOTHE0753 was corrected by hand the same way) and Playcode credited for the files.
  test "a new play starts with the project's header texts", %{conn: conn} do
    code = new_code()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/new")
    save(view, Map.put(code_fields(code), "title", "Sémiramis"))

    xml = code |> Catalogue.get_play_by_code!() |> export_tei()

    assert [blurb, credit] = xml_texts(xml, "p", within: "projectDesc")
    assert blurb =~ "La Biblioteca Digital EMOTHE (antes denominada Colección de Textos"
    assert credit =~ ~r/^Bogdan Mircea .* Playcode, .* paralelo/
    assert [funder] = xml_texts(xml, "funder")

    assert funder =~
             ~r/^Ministerio .* PID2022-136431NB-C65 \(2023-09-01 \/ 2027-08-31\); .* FFI2009-12730/

    assert xml_texts(xml, "sponsor") == [
             "Plan Nacional de Investigación Científica, Desarrollo e Innovación Tecnológica (Plan Nacional de I+D+i)"
           ]

    assert xml_texts(xml, "publisher") == ["ARTELOPE/EMOTHE Universitat de València"]

    assert xml_texts(xml, "authority") == [
             "Universitat de València - Estudi General. http://www.uv.es"
           ]

    assert xml_texts(xml, "pubPlace", within: "publicationStmt") == ["Valencia"]

    assert xml_texts(xml, "p", within: "availability") == [
             ~s(La Biblioteca Digital EMOTHE: The Classics of Early Modern European Theatre pertenece al proyecto EMOTHE del grupo de investigación ARTELOPE y ofrece en la web textos completos en acceso abierto, según la licencia que se indique. Se ruega citar la procedencia: "Oleza, Joan et al. EMOTHE: The Classics of Early Modern European Theatre. Valencia: ARTELOPE/EMOTHE Universitat de València, 2010-. https://emothe.uv.es/biblioteca/")
           ]
  end

  # The header texts fill a new play's form once; a researcher who empties one means it.
  test "a header text emptied in a new play's form stays empty", %{conn: conn} do
    code = new_code()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/new")
    view |> form("#play-form", play: %{"funder" => ""}) |> render_change()
    save(view, Map.put(code_fields(code), "title", "Sémiramis"))

    assert code |> Catalogue.get_play_by_code!() |> export_tei() |> xml_texts("funder") == []
  end

  test "a library chosen in a new play's form fills the header texts left blank", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/admin/plays/new")
    view |> form("#play-form", play: %{"project_description" => ""}) |> render_change()

    view
    |> form("#play-form", play: %{"library" => "AL"})
    |> render_change(%{"_target" => ["play", "library"]})

    save(view, %{"title" => "La discreta enamorada", "slug" => "LaDiscretaEnamorada"})
    code = "AL0001_LaDiscretaEnamorada"

    assert [description] =
             code
             |> Catalogue.get_play_by_code!()
             |> export_tei()
             |> xml_texts("p", within: "projectDesc")

    assert description =~ "El proyecto Artelope"
  end

  # The acknowledgement the funding agency asks for, which readers see, in the play's
  # language: a "Nota a esta edición digital" the team wrote by hand in 25 plays.
  describe "a new play's note on the digital edition" do
    defp new_play_front(conn, language) do
      code = new_code()
      {:ok, view, _html} = live(conn, ~p"/admin/plays/new")
      save(view, Map.merge(code_fields(code), %{"title" => "Sémiramis", "language" => language}))

      code
      |> Catalogue.get_play_by_code!()
      |> export_tei()
      |> xml_elements("div", within: "front")
    end

    test "acknowledges the funding in the play's language", %{conn: conn} do
      assert [{%{"type" => "nota_edicion_digital"}, note}] = new_play_front(conn, "fr")
      assert note =~ ~r/^Note sur cette édition numérique Cette publication /
    end

    # The Italian wording first sent named the project before, PID2019-104045GB-C54.
    for language <- ~w(es en fr it pt) do
      test "names the current project in #{language}", %{conn: conn} do
        assert [{%{"type" => "nota_edicion_digital"}, note}] =
                 new_play_front(conn, unquote(language))

        assert note =~ "PID2022-136431NB-C65"
      end
    end

    test "is left out in a language with no wording yet", %{conn: conn} do
      assert new_play_front(conn, "ca") == []
    end
  end

  # A TEI file names a translation's original by its short code; a play imported before
  # its original waits for it, and the original may well be typed in by hand.
  defp waiting_translation(original_code) do
    import_tei!(
      tei(
        title_stmt: ~s(<title type="traduccion">Los amores</title>),
        file_desc:
          ~s(<notesStmt><relatedItem type="original" target="#{original_code}"/></notesStmt>)
      )
    )
  end

  test "a new play is the original a waiting translation named", %{conn: conn} do
    short = new_code()
    translation = waiting_translation(short)
    {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

    save(view, Map.put(code_fields(short <> "_Pyrame"), "title", "Pyrame"))

    original = Catalogue.get_play_by_code!(short <> "_Pyrame")
    assert Catalogue.get_play!(translation.id).parent_play_id == original.id
  end

  test "an original picked by hand stays when the one the file named arrives",
       %{conn: conn} do
    short = new_code()
    translation = waiting_translation(short)
    chosen = play_fixture(%{"title" => "Chosen"})
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{translation.id}/edit")

    render_click(view, "pick_parent", %{"id" => chosen.id, "label" => chosen.title})
    save(view, %{"title" => translation.title})
    import_tei!(tei(code: short <> "_Pyrame"))

    assert Catalogue.get_play!(translation.id).parent_play_id == chosen.id
  end

  test "a play without a title is not saved, and the form says why", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/admin/plays/new")

    html = save(view, %{"title" => ""})

    assert html =~ error("can't be blank")
    assert Catalogue.list_plays() == []
  end

  # The site files a play's pages under its code: renamed, the play left the site at the
  # next Generate and nothing put it back.
  test "a complete play's code cannot be changed", %{conn: conn} do
    play = mark_complete!(play_fixture())
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    assert render(view) =~ t("A published play keeps its code: it is its address on the site.")

    view
    |> form("#play-form", play: %{"title" => "Publicada"})
    |> render_submit(%{
      "play" => %{"number" => "#{100_000 + System.unique_integer([:positive])}"}
    })

    assert %{code: code, title: "Publicada"} = Catalogue.get_play!(play.id)
    assert code == play.code
  end

  test "an edit is saved", %{conn: conn} do
    play = play_fixture(%{"title" => "Original Title"})
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    save(view, %{"title" => "Updated Title"})

    assert_redirect(view, ~p"/admin/plays/#{play.id}")
    assert Catalogue.get_play!(play.id).title == "Updated Title"
  end

  # Question 40: what three files call a version is kept as a kind until the project says
  # what it is; then a curator changes it here.
  test "a play's kind can be set to a version", %{conn: conn} do
    play = play_fixture()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    save(view, %{"relationship_type" => "version"})

    assert Catalogue.get_play!(play.id).relationship_type == "version"
  end

  test "a play's form can be set by hand, and later edits to its text keep it",
       %{conn: conn} do
    %{play: play, line_group: line_group, scene: scene} = play_with_structure_fixture()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    save(view, %{"form" => "prose"})
    assert play.id |> Catalogue.get_play!() |> Play.form() == "prose"

    # Every content write refreshes the derived data, which recomputes
    # auto_form from the text (this fixture holds verse and prose, so automatic says
    # "mixed" since question 23's nine tenths; it said "verse" before); the curator's
    # choice stands.
    {:ok, _} =
      Playcode.PlayContent.create_element(%{
        play_id: play.id,
        division_id: scene.id,
        parent_id: line_group.id,
        type: "verse_line",
        content: "otro verso",
        line_number: "99",
        position: 99
      })

    recomputed = Catalogue.get_play!(play.id)
    assert recomputed.auto_form == "mixed"
    assert Play.form(recomputed) == "prose"
  end

  test "left automatic, the form follows the text", %{conn: conn} do
    %{play: play} = play_with_structure_fixture()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    save(view, %{"form" => "prose"})
    assert play.id |> Catalogue.get_play!() |> Play.form() == "prose"

    # A save redirects away from the form, so open it again. "" is the select's Automatic
    # option: it clears the earlier override.
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
    save(view, %{"form" => ""})

    # The fixture holds verse and prose, so automatic says "mixed". It said "verse" while
    # the fixture's content writes left auto_form unrefreshed; they refresh it themselves now.
    saved = Catalogue.get_play!(play.id)
    assert saved.form == nil
    assert Play.form(saved) == "mixed"
  end

  test "the research metadata is saved: historical time and composition date",
       %{conn: conn} do
    play = play_fixture()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    save(view, %{
      "historical_time" => "siglo_xvii",
      "historical_time_note" => "Contemporary. Reign of Philip IV.",
      "composition_date_from" => "1606",
      "composition_date_to" => "1607",
      "composition_date_note" => "1606; 1607"
    })

    saved = Catalogue.get_play!(play.id)

    assert {saved.historical_time, saved.historical_time_note} ==
             {"siglo_xvii", "Contemporary. Reign of Philip IV."}

    assert {saved.composition_date_from, saved.composition_date_to, saved.composition_date_note} ==
             {1606, 1607, "1606; 1607"}
  end

  # One box per note and an empty one for a new note; a note emptied is removed.
  test "the notes on the edition are changed, removed and added", %{conn: conn} do
    play =
      import_tei!(
        tei(file_desc: "<notesStmt><note>Primera.</note><note>Segunda.</note></notesStmt>")
      )

    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    save(view, %{"edition_notes" => ["Primera, corregida.", "", "Tercera.\r\nOtra línea."]})

    assert Catalogue.get_play!(play.id).edition_notes ==
             ["Primera, corregida.", "Tercera.\nOtra línea."]
  end

  test "while typing, a new note adds one empty box and an emptied one keeps its box",
       %{conn: conn} do
    play = import_tei!(tei(file_desc: "<notesStmt><note>Primera.</note></notesStmt>"))
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
    boxes = fn -> Enum.count(0..3, &has_element?(view, "#play_edition_notes_#{&1}")) end

    assert boxes.() == 2

    # The browser sends every box, the new empty one too.
    for typed <- ["N", "Nu", "Nueva"] do
      view
      |> form("#play-form", play: %{"edition_notes" => ["Primera.", typed, ""]})
      |> render_change()

      assert boxes.() == 3
    end

    view |> form("#play-form", play: %{"edition_notes" => ["", ""]}) |> render_change()
    assert boxes.() == 2

    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play_fixture().id}/edit")
    assert has_element?(view, "#play_edition_notes_0")
    refute has_element?(view, "#play_edition_notes_1")
  end

  defp revisions(play) do
    play.id
    |> Catalogue.get_play!()
    |> Map.fetch!(:revisions)
    |> Enum.map(&{&1.date, &1.people, &1.description, &1.note})
  end

  defp history_play do
    import_tei!(
      tei(
        revision_desc: """
        <change><date>2021</date> <persName>Muñoz Pons, Carlos</persName> Revisión</change>
        <change><date>2016</date></change>
        """
      )
    )
  end

  # A row per change, "Add change" for a new one and Remove for one to go, as a variant's
  # readings are edited; a row left empty is no change.
  test "the revision history is changed, a change removed and one added", %{conn: conn} do
    play = history_play()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    view |> form("#play-form") |> render_change(%{play: %{"revisions_delete" => ["0"]}})
    view |> form("#play-form") |> render_change(%{play: %{"revisions_order" => ["0", "new"]}})

    view
    |> form("#play-form")
    |> render_change(%{play: %{"revisions_order" => ["0", "1", "new"]}})

    save(view, %{
      "revisions" => %{
        "0" => %{"people" => "Muñoz Pons, Carlos; Tronch Pérez, Jesús"},
        "1" => %{"date" => "2026", "people" => "Mircea, Bogdan", "note" => "Acotaciones."}
      }
    })

    assert revisions(play) == [
             {"2016", "Muñoz Pons, Carlos; Tronch Pérez, Jesús", nil, nil},
             {"2026", "Mircea, Bogdan", nil, "Acotaciones."}
           ]
  end

  # Found by the review of 2026-10-18: blank rows were dropped while typing, so the rows
  # after one being emptied moved up under the editor's cursor.
  test "a change emptied while typing keeps the rows where they are, and goes on saving",
       %{conn: conn} do
    play = history_play()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
    blank = %{"date" => "", "people" => "", "description" => "", "note" => ""}

    view |> form("#play-form", play: %{"revisions" => %{"0" => blank}}) |> render_change()
    assert has_element?(view, ~s(#play_revisions_1_date[value="2016"]))

    save(view, %{"revisions" => %{"0" => blank}})
    assert revisions(play) == [{"2016", nil, nil, nil}]
  end

  # Found by the review of 2026-10-18: a copy button rebuilt the form from the changeset,
  # the revision history with it, and crashed the page.
  test "a copy button keeps the revision history", %{conn: conn} do
    play = history_play()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    render_click(view, "copy_field", %{"source" => "title", "target" => "original_title"})
    save(view, %{})

    assert Catalogue.get_play!(play.id).original_title == play.title

    assert revisions(play) == [
             {"2021", "Muñoz Pons, Carlos", "Revisión", nil},
             {"2016", nil, nil, nil}
           ]

    {:ok, view, _html} = live(conn, ~p"/admin/plays/new")
    assert render_click(view, "copy_field", %{"source" => "title", "target" => "title_sort"})
  end

  test "half a composition date is refused", %{conn: conn} do
    play = play_fixture()
    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

    html = save(view, %{"composition_date_from" => "1606"})

    assert html =~ error("must be given together with the end year")
    assert Catalogue.get_play!(play.id).composition_date_from == nil
  end

  # Hamlet's apparatus is unfinished (question 2): its variants are hidden from readers
  # until its editor has finished, and the file still carries them.
  test "Show variant readings off hides the variants from readers, never from the file",
       %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="1">uno<app n="1"><rdg wit="#B">dos</rdg></app> tres</l></sp></div1>)
      )
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()

    {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
    save(view, %{"show_variants" => "false"})

    hidden? = fn ->
      {:ok, page, _html} = live(conn, ~p"/plays/#{play.code}")

      not has_element?(page, ~s(button[aria-label^="#{t("Textual variant")}"])) and
        not has_element?(page, "label", t("Variants"))
    end

    assert hidden?.()
    assert [%{n: "1"}] = xml_apps(export_tei(play))

    # A re-import of its file leaves the setting as the curator left it.
    {:ok, _} = play |> export_tei() |> write_tmp!() |> Playcode.Import.TeiImport.import_file()
    assert hidden?.()
  end

  # Only seven plays have an apparatus: elsewhere the box would be ticked and do nothing.
  describe "the variants box" do
    test "is left out of a play without variants, and saving keeps the setting",
         %{conn: conn} do
      play = play_fixture()
      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

      refute has_element?(view, "#play-form label", t("Show variant readings"))

      save(view, %{"title" => "Sin variantes"})
      assert Catalogue.get_play!(play.id).show_variants
    end

    test "shows how many variants it hides", %{conn: conn} do
      play =
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="1">uno<app n="1"><rdg wit="#B">dos</rdg></app> tres<note type="editor">Glosa</note><app n="2"><rdg wit="#B">cuatro</rdg></app></l></sp></div1>)
        )
        |> import_tei!()

      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

      assert has_element?(view, "#play-form label", t("Show variant readings"))

      assert has_element?(
               view,
               "#play-form p",
               n(
                 "Shows readers the play's one variant; the TEI file always keeps it.",
                 "Shows readers the play's %{count} variants; the TEI file always keeps them.",
                 2
               )
             )
    end
  end

  # Publishing is the play page's Estado toggle; a second switch here was a stale copy
  # waiting to be saved over it.
  describe "Complete" do
    test "is not on the form", %{conn: conn} do
      play = play_fixture()

      for path <- [~p"/admin/plays/new", ~p"/admin/plays/#{play.id}/edit"] do
        {:ok, view, _html} = live(conn, path)
        refute has_element?(view, "#play-form input[name='play[is_complete]']"), path
      end
    end

    test "is kept as it was when the form is saved", %{conn: conn} do
      for complete? <- [true, false] do
        play = play_fixture(%{"is_complete" => complete?})
        {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

        save(view, %{"title" => "Guardada"})
        assert Catalogue.get_play!(play.id).is_complete == complete?
      end
    end
  end

  # Question 58: the editor's reminders leave the files and stay in Playcode, where only the
  # team reads them.
  describe "a team note" do
    @note "Recordatorio: cotejar la jornada II con la príncipe."

    setup %{conn: conn} do
      play =
        tei(
          body: ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="1">Verso</l></sp></div1>)
        )
        |> import_tei!()
        |> mark_complete!()

      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
      save(view, %{"team_note" => @note})
      %{play: play}
    end

    test "is saved, shown on the form and kept by a re-import", %{conn: conn, play: play} do
      file = play |> export_tei() |> write_tmp!()
      # The import page and --dry-run say the re-import keeps it.
      assert {:ok, preview} = Playcode.Import.TeiImport.preview_import(file)
      assert :team_note in preview.preserves_fields
      {:ok, _} = Playcode.Import.TeiImport.import_file(file)

      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
      assert view |> element("#play-form textarea[name='play[team_note]']") |> render() =~ @note
    end

    test "is printed nowhere and written to no file", %{conn: conn, play: play} do
      {:ok, _page, html} = live(conn, ~p"/plays/#{play.code}")
      refute html =~ "Recordatorio"

      for path <- [~p"/export/#{play.id}/tei", ~p"/export/#{play.id}/html"] do
        refute get(conn, path).resp_body =~ "Recordatorio", path
      end

      dir = Playcode.StaticSiteHelpers.generate!([play], all: true)

      for file <- Path.wildcard(Path.join(dir, "**/*")), File.regular?(file) do
        refute File.read!(file) =~ "Recordatorio", file
      end
    end
  end

  describe "the numbering rule" do
    defp numbered_play(header, numbers) do
      lines = Enum.map_join(numbers, &~s(<l n="#{&1}">Verso</l>))

      import_tei!(
        tei(
          encoding_desc: header,
          body: ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker>#{lines}</sp></div1>)
        )
      )
    end

    defp numbers(play), do: for({attrs, _} <- xml_lines(export_tei(play), "l"), do: attrs["n"])

    test "switching Manual off says how many numbers will change, and saves on the second submit",
         %{conn: conn} do
      play = numbered_play(manual_numbering(), ["5", "9"])
      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

      html = save(view, %{"numbering_manual" => "false"})

      assert html =~
               n(
                 "%{count} verse or paragraph will be renumbered. Save again to confirm.",
                 "%{count} verses or paragraphs will be renumbered. Save again to confirm.",
                 2
               )

      assert Catalogue.get_play!(play.id).numbering_manual

      assert {:error, {:live_redirect, _}} = save(view, %{"numbering_manual" => "false"})
      refute Catalogue.get_play!(play.id).numbering_manual
      assert numbers(play) == ["1", "2"]
    end

    # The count was for the rule submitted; once the form changes it may be wrong, and the
    # next submit counts again.
    test "a change to the form clears the count it no longer matches", %{conn: conn} do
      play = numbered_play(manual_numbering(), ["5", "9"])
      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")
      save(view, %{"numbering_manual" => "false"})

      html =
        view
        |> form("#play-form", play: %{"numbering_type" => "S"})
        |> render_change()

      refute html =~ "Save again to confirm"
      refute html =~ "Guarda de nuevo para confirmar"
    end

    test "a save that moves no number saves at once", %{conn: conn} do
      play = numbered_play(nil, ["1", "2"])
      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

      assert {:error, {:live_redirect, _}} = save(view, %{"title" => "Otro título"})
      assert Catalogue.get_play!(play.id).title == "Otro título"
      assert numbers(play) == ["1", "2"]
    end

    test "the rule's three fields are on the form", %{conn: conn} do
      play = numbered_play(nil, ["1"])
      {:ok, view, _html} = live(conn, ~p"/admin/plays/#{play.id}/edit")

      assert has_element?(view, "#play-form select[name='play[numbering_type]']")
      assert has_element?(view, "#play-form select[name='play[numbering_restart]']")
      assert has_element?(view, "#play-form input[name='play[numbering_manual]'][type=checkbox]")
    end
  end
end
