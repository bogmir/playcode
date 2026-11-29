defmodule PlaycodeWeb.Admin.PlayNotesLiveTest do
  use PlaycodeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Playcode.ImportHelpers
  import Playcode.TestFixtures

  alias Playcode.PlayContent

  setup %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <div2 type="escena" n="1"><head>Escena 1</head>
              <sp><speaker>ANA<note n="1" type="sin_tipo"><p>La dama.</p></note></speaker>
                <l n="12">Nous voyent<note n="2" type="traductor"><term>voyent</term><p>Forma arcaica.</p><p>Dos sílabas.</p></note> dans la ville</l>
                <l n="13">Ni un ratón se ha movido.<note n="3" type="editor"><p>Expresión de soldado, según Moratín.</p></note></l>
              </sp>
            </div2>
          </div1>
          """
        )
      )

    {:ok, view, _html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    [ana, voyent, movido] = notes(play)
    %{play: play, view: view, ana: ana, voyent: voyent, movido: movido}
  end

  test "a glossed word in italics is listed in italics", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">Nous voyent<note n="2" type="editor"><term><emph>voyent</emph></term><p>Forma arcaica.</p></note> dans la ville</l></sp></div1>)
        )
      )

    {:ok, _view, html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    refute html =~ "&lt;&lt;"

    assert "voyent" in (html
                        |> LazyHTML.from_fragment()
                        |> LazyHTML.query(".note-glossed em")
                        |> Enum.map(&LazyHTML.text/1))
  end

  # The play's notes in reading order, as the public page numbers them.
  defp notes(play) do
    play.id
    |> PlayContent.load_play_content()
    |> Playcode.PlayContent.Note.reading_order()
  end

  defp doc(view), do: view |> render() |> LazyHTML.from_fragment()

  defp texts(view, selector),
    do:
      view
      |> doc()
      |> LazyHTML.query(selector)
      |> Enum.map(&(&1 |> LazyHTML.text() |> String.replace(~r/\s+/u, " ") |> String.trim()))

  defp rows(view), do: view |> doc() |> LazyHTML.query("#notes li") |> LazyHTML.attribute("id")

  defp row(note), do: "note-#{note.id}"

  # Review focus 2: a variant may have no note of its own.
  test "a variant is listed as a textual variant, filtered by, and edited with its readings",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">mucho la hermosura llama<app type="substantive" n="908"><lem wit="#H">llama</lem><rdg wit="#P3">falta</rdg></app>, y<note n="1" type="editor"><p>Glosa.</p></note></l></sp></div1>)
        )
      )

    {:ok, view, _html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    [variant, note] = notes(play)

    # The variants are numbered apart from the notes, so a variant has an asterisk, as in
    # the line beside it, and not a number a note has too.
    assert texts(view, "##{row(variant)} .note-number") == ["*"]
    assert texts(view, "##{row(note)} .note-number") == ["1"]

    view |> form("#notes-filter", filter: %{type: "variante"}) |> render_change()
    assert rows(view) == [row(variant)]
    assert texts(view, "##{row(variant)} .note-type") == [t("Textual variant")]
    assert texts(view, "##{row(variant)} .note-context") == ["mucho la hermosura llama*, y"]
    assert texts(view, "##{row(variant)} .note-body p") == ["#H llama · #P3 falta"]

    view |> element("##{row(variant)} button", t("Edit")) |> render_click()

    view
    |> form("#note-form",
      note: %{"readings" => %{"1" => %{"text" => "infama"}}, "body" => "Por la rima."}
    )
    |> render_submit()

    assert [
             %{
               n: "908",
               type: "substantive",
               readings: [{"lem", "#H", "llama", nil}, {"rdg", "#P3", "infama", nil}],
               note: "Por la rima."
             }
           ] = xml_apps(export_tei(play))
  end

  # EMOTHE0560 has both: the apparatus and three ordinary notes of kind "variantes".
  test "a note of kind variantes is a textual variant, filtered with the variants",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">mucho la hermosura llama<app type="substantive" n="908"><lem wit="#H">llama</lem><rdg wit="#P3">falta</rdg></app>, y<note n="1" type="variantes"><p>P3 omite.</p></note></l></sp></div1>)
        )
      )

    {:ok, view, _html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    [variant, note] = notes(play)

    assert texts(view, "#notes-filter select option") == [t("All types"), t("Textual variant")]

    view |> form("#notes-filter", filter: %{type: "variante"}) |> render_change()
    assert rows(view) == [row(variant), row(note)]
    assert texts(view, "##{row(note)} .note-type") == [t("Textual variant")]

    # Not a type to choose: a note so typed would read like an entry of the apparatus
    # without being one ("Add variant" makes those). The three notes keep theirs.
    view |> element("##{row(note)} button", t("Edit")) |> render_click()
    options = view |> doc() |> LazyHTML.query(~s(#note-form select[name="note[type]"] option))

    refute t("Textual variant") in Enum.map(options, &String.trim(LazyHTML.text(&1)))
    assert LazyHTML.attribute(LazyHTML.query(options, "[selected]"), "value") == ["variantes"]
  end

  # Question 63: a subject (a place, a prop, a Latinism) is the kind of the <rs> around the
  # words, not of a note. The 151 notes the files type so are converted (task A8); until
  # then they keep their kind, its name and its filter.
  test "a subject is not a kind of note to choose; a note so typed keeps its kind",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">en Fressingfield<note n="1" type="toponimo_accion"><term>Fressingfield</term><p>Un pueblo.</p></note></l></sp></div1>)
        )
      )

    {:ok, view, _html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    [note] = notes(play)

    assert texts(view, "#notes-filter select option") == [
             t("All types"),
             t("Place of the action")
           ]

    assert texts(view, "##{row(note)} .note-type") == [t("Place of the action")]

    view |> element("##{row(note)} button", t("Edit")) |> render_click()
    options = view |> doc() |> LazyHTML.query(~s(#note-form select[name="note[type]"] option))
    labels = Enum.map(options, &String.trim(LazyHTML.text(&1)))

    assert t("Place of the action") in labels
    refute t("Latinism") in labels
    refute t("Place mentioned") in labels

    assert LazyHTML.attribute(LazyHTML.query(options, "[selected]"), "value") == [
             "toponimo_accion"
           ]
  end

  # A tag inside a note's text or term is searched by its words, not its markup.
  test "the filter reads a tagged name's words, not its tag", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">las cuestas<note n="1" type="editor"><p>Las cuestas en <rs type="toponimo_aludido">Toledo</rs>.</p></note></l></sp></div1>)
        )
      )

    {:ok, view, _html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    [note] = notes(play)

    view |> form("#notes-filter", filter: %{q: "en toledo"}) |> render_change()
    assert rows(view) == [row(note)]

    view |> form("#notes-filter", filter: %{q: "toponimo"}) |> render_change()
    assert rows(view) == []
  end

  # A reading with nothing in it (a damaged entry, kept as written) adds no stray " · ".
  test "a variant's list entry skips a reading with nothing in it", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ANA</speaker><l n="1">mucho<app><lem wit="#H">llama</lem><rdg/><rdg wit="#P3">falta</rdg></app> y</l></sp></div1>)
        )
      )

    {:ok, view, _html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    assert texts(view, "#notes .note-body p") == ["#H llama · #P3 falta"]
  end

  test "a note on an act's closing words comes after its scenes' notes, as the act prints them",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
            <div2 type="escena" n="1"><head>Escena 1</head>
              <sp><speaker>ANA</speaker><l n="1">Primero.<note n="1" type="editor"><p>Uno.</p></note></l></sp>
            </div2>
            <trailer>FIN DEL ACTO<note n="2" type="editor"><p>Dos.</p></note></trailer>
          </div1>
          """
        )
      )

    {:ok, view, _html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    assert texts(view, "#notes li .note-number") == ["1", "2"]
    assert texts(view, "#notes li .note-body") == ["Uno.", "Dos."]
  end

  test "the play has a Notes tab beside Content", %{conn: conn, play: play} do
    {:ok, view, _html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/content")

    assert has_element?(view, ~s(a[href="/admin/plays/#{play.id}/notes"]), t("Notes"))
  end

  test "lists each note in reading order: number, type, word, place, context and text", %{
    view: view,
    ana: ana,
    voyent: voyent,
    movido: movido
  } do
    assert rows(view) == [row(ana), row(voyent), row(movido)]

    assert texts(view, "##{row(voyent)} .note-number") == ["2"]
    assert texts(view, "##{row(voyent)} .note-type") == [t("Translator's note")]
    assert texts(view, "##{row(voyent)} .note-glossed") == ["voyent"]

    assert texts(view, "##{row(voyent)} .note-where") == [
             "Acto I, Escena 1, #{t("line %{n}", n: 12)}"
           ]

    # The text it hangs on, the note's number where the note is.
    assert texts(view, "##{row(voyent)} .note-context") == ["Nous voyent2 dans la ville"]
    assert texts(view, "##{row(voyent)} .note-body p") == ["Forma arcaica.", "Dos sílabas."]

    # A type with no label of its own reads as a plain note.
    assert texts(view, "##{row(ana)} .note-type") == [t("Note")]
  end

  test "filters by type, by words of the text or term, and to notes without a term", %{
    view: view,
    ana: ana,
    voyent: voyent,
    movido: movido
  } do
    view |> form("#notes-filter", filter: %{type: "traductor"}) |> render_change()
    assert rows(view) == [row(voyent)]
    assert texts(view, "#notes-count") == [t("%{shown} of %{total} notes", shown: 1, total: 3)]

    # Accents and case do not matter.
    view |> form("#notes-filter", filter: %{type: "", q: "MORATIN"}) |> render_change()
    assert rows(view) == [row(movido)]

    view |> form("#notes-filter", filter: %{q: "", no_term: "true"}) |> render_change()
    assert rows(view) == [row(ana), row(movido)]

    view |> form("#notes-filter", filter: %{no_term: "false"}) |> render_change()
    assert rows(view) == [row(ana), row(voyent), row(movido)]
  end

  test "edits a note where it is listed: its type, word, term and text", %{
    view: view,
    play: play,
    movido: movido
  } do
    view |> element("##{row(movido)} button", t("Edit")) |> render_click()

    view
    |> form("#note-form",
      note: %{
        type: "autor",
        offset: String.length("Ni un ratón"),
        term: "ratón",
        body: "Nuevo texto.\n\nSegundo párrafo."
      }
    )
    |> render_submit()

    saved = PlayContent.get_note(play.id, movido.id)
    assert {saved.type, saved.offset, saved.term} == {"autor", 11, "ratón"}
    assert saved.body == "Nuevo texto.\n\nSegundo párrafo."

    refute has_element?(view, "#note-form")
    assert texts(view, "##{row(movido)} .note-body p") == ["Nuevo texto.", "Segundo párrafo."]
    assert texts(view, "##{row(movido)} .note-context") == ["Ni un ratón3 se ha movido."]
    assert render(view) =~ t("Note saved.")
  end

  test "keeps a type the select does not list when only the text changes", %{
    view: view,
    play: play,
    ana: ana
  } do
    view |> element("##{row(ana)} button", t("Edit")) |> render_click()
    view |> form("#note-form", note: %{body: "Otra glosa."}) |> render_submit()

    saved = PlayContent.get_note(play.id, ana.id)
    assert {saved.type, saved.body} == {"sin_tipo", "Otra glosa."}
  end

  test "cancelling leaves the note as it was", %{view: view, play: play, voyent: voyent} do
    view |> element("##{row(voyent)} button", t("Edit")) |> render_click()
    view |> element("#note-form button", t("Cancel")) |> render_click()

    refute has_element?(view, "#note-form")
    assert PlayContent.get_note(play.id, voyent.id).body == voyent.body
  end

  test "deletes a note", %{view: view, play: play, voyent: voyent} do
    view |> element("##{row(voyent)} button", t("Delete")) |> render_click()

    refute has_element?(view, "##{row(voyent)}")
    assert PlayContent.get_note(play.id, voyent.id) == nil
  end

  test "an id that is not one of the play's notes changes nothing and says so", %{
    view: view,
    voyent: voyent
  } do
    other =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>B</speaker><l n="1">otro<note n="1"><p>Ajena.</p></note></l></sp></div1>)
        )
      )

    [foreign] = notes(other)

    for id <- [foreign.id, Ecto.UUID.generate(), "not-a-uuid"] do
      render_click(view, "edit", %{"id" => id})
      refute has_element?(view, "#note-form")
      assert render(view) =~ t("That item no longer exists. The list has been refreshed.")

      render_click(view, "delete", %{"id" => id})
    end

    assert PlayContent.get_note(other.id, foreign.id).body == foreign.body
    assert has_element?(view, "##{row(voyent)}")
  end

  test "follows edits made elsewhere, keeping an open form", %{
    view: view,
    play: play,
    voyent: voyent,
    movido: movido
  } do
    view |> element("##{row(voyent)} button", t("Edit")) |> render_click()

    {:ok, _} = PlayContent.update_note(movido, %{body: "Cambiada en otra pestaña."})
    send(view.pid, {:play_content_changed, play.id})

    assert texts(view, "##{row(movido)} .note-body p") == ["Cambiada en otra pestaña."]
    assert has_element?(view, "#note-form")
  end

  test "opens the line in Content, where notes are added", %{
    conn: conn,
    view: view,
    play: play,
    movido: movido
  } do
    [href] =
      view
      |> doc()
      |> LazyHTML.query("##{row(movido)} a")
      |> Enum.filter(&(LazyHTML.text(&1) =~ t("Open in Content")))
      |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))

    assert href == "/admin/plays/#{play.id}/content?element=#{movido.element_id}"

    {:ok, content, _html} =
      conn |> log_in_user(user_fixture(role: :researcher)) |> live(href)

    assert content
           |> element(~s(#content-modal section[aria-label="#{t("Notes")}"]))
           |> render() =~ "Moratín"
  end

  test "a play without notes says where to add them", %{conn: conn} do
    play = play_fixture()

    {:ok, _view, html} =
      conn
      |> log_in_user(user_fixture(role: :researcher))
      |> live(~p"/admin/plays/#{play.id}/notes")

    assert html =~ t("No notes yet. Add them to a line in Content.")
  end
end
