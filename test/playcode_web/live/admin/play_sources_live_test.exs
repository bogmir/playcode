defmodule PlaycodeWeb.Admin.PlaySourcesLiveTest do
  use PlaycodeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Playcode.TestFixtures
  import Playcode.ImportHelpers

  setup %{conn: conn} do
    %{conn: log_in_user(conn, user_fixture(role: :researcher)), play: play_fixture()}
  end

  defp bibl(play, tag), do: xml_texts(export_tei(play), tag, within: "bibl")

  test "a source added, corrected and removed here is what the play's TEI cites",
       %{conn: conn, play: play} do
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}/sources")

    lv |> element("button", t("Add source")) |> render_click()

    lv
    |> form("#source-form",
      play_source: %{
        "title" => "El Rey Lear",
        "author" => "Shakespeare, William",
        "pub_place" => "Barcelona",
        "canon60_editor" => "Fernández Mosquera, Santiago",
        "distributor" => "  Gallica "
      }
    )
    |> render_submit()

    assert {bibl(play, "title"), bibl(play, "author"), bibl(play, "pubPlace")} ==
             {["El Rey Lear"], ["Shakespeare, William"], ["Barcelona"]}

    assert bibl(play, "editor") == ["Fernández Mosquera, Santiago"]

    # Kept as the file gives it back, and shown on the source's card.
    [source] = Playcode.Catalogue.list_play_sources(play.id)
    assert source.distributor == "Gallica"
    assert has_element?(lv, "#source-#{source.id}", "Gallica")
    lv |> element("#source-#{source.id} button", t("Edit")) |> render_click()
    lv |> form("#source-form", play_source: %{"pub_date" => "1908"}) |> render_submit()

    assert bibl(play, "date") == ["1908"]

    lv |> element("#source-#{source.id} button", t("Delete")) |> render_click()
    assert bibl(play, "title") == []
  end

  # Typed by hand, each researcher wrote the role and language their own way.
  test "the editor's role and the language are picked from lists, and the file names them",
       %{conn: conn, play: play} do
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}/sources")
    lv |> element("button", t("Add source")) |> render_click()
    assert has_element?(lv, "#source-form option", t("Critical edition editor"))
    assert has_element?(lv, "#source-form option", t("Dutch"))

    lv
    |> form("#source-form",
      play_source: %{
        "title" => "Le Cid",
        "editor" => "Fievre, Paul",
        "editor_role" => "textual_editor",
        "language" => "fra"
      }
    )
    |> render_submit()

    xml = export_tei(play)

    assert xml_elements(xml, "editor", within: "bibl") == [
             {%{"role" => "textual_editor"}, "Fievre, Paul"}
           ]

    assert bibl(play, "lang") == ["fra"]

    [source] = Playcode.Catalogue.list_play_sources(play.id)
    assert has_element?(lv, "#source-#{source.id}", t("Textual editor"))
    assert has_element?(lv, "#source-#{source.id}", t("French"))
  end

  # The corpus files say role="traductor" and <lang>Español</lang>.
  test "a file's role and language words arrive as the lists' codes", %{conn: conn} do
    play =
      import_tei!(
        tei(
          source_desc: """
          <bibl><title>Hamlet</title><editor role="traductor">Moratín, Leandro</editor>
            <lang>Español</lang></bibl>
          """
        )
      )

    xml = export_tei(play)

    assert xml_elements(xml, "editor", within: "bibl") == [
             {%{"role" => "translator"}, "Moratín, Leandro"}
           ]

    assert bibl(play, "lang") == ["spa"]

    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}/sources")
    assert has_element?(lv, "[id^=source-]", t("Translator"))
  end

  # Italics are written <<…>>, as in FileMaker and every other text of a play.
  test "a reference shows its marked title in italics", %{conn: conn, play: play} do
    {:ok, source} =
      Playcode.Catalogue.create_play_source(%{
        "play_id" => play.id,
        "note" => "Corneille, Pierre. <<Le Cid>>. Paris, 1637."
      })

    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}/sources")
    assert has_element?(lv, "#source-#{source.id} em", "Le Cid")
    refute render(lv) =~ "&lt;&lt;Le Cid"
  end

  # As for editors: an id from the browser that is not this play's source changes
  # nothing, crashes nothing, and says so.
  test "a source that is not this play's is neither edited nor deleted",
       %{conn: conn, play: play} do
    {:ok, theirs} =
      Playcode.Catalogue.create_play_source(%{"play_id" => play_fixture().id, "title" => "Ajena"})

    for event <- ["edit_source", "delete_source"],
        id <- [theirs.id, Ecto.UUID.generate(), "not-an-id"] do
      {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}/sources")

      assert render_click(lv, event, %{"id" => id}) =~
               t("That item no longer exists. The list has been refreshed."),
             "#{event} #{id}"

      refute has_element?(lv, "#source-form")
    end

    assert [%{title: "Ajena"}] = Playcode.Catalogue.list_play_sources(theirs.play_id)
  end
end
