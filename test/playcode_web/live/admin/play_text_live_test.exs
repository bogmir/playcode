defmodule PlaycodeWeb.Admin.PlayTextLiveTest do
  @moduledoc """
  /admin/plays/:id/text: a play's .docx, premarked or typed with no tags, read into pieces,
  the rules' doubts and the import's warnings on their rows, the review, and the import. The
  rules and the premarked text are text_from_word_test.exs's, the draft word_draft_test.exs's.
  """
  use PlaycodeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Playcode.TestFixtures
  import Playcode.ImportHelpers, only: [docx: 1, docx_body: 1]

  alias Playcode.{ActivityLog, Catalogue, PlayContent}

  @ejercicio "test/fixtures/word_files/ejercicio.docx"

  # What the import mends (a name before the speech's own tag, prose carried over untagged,
  # a closing THE END) warns of nothing, so each line here is a kind it cannot mend.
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

  @scene [
    "[I.i]",
    "Enter BARABAS in his counting-house.",
    "BARABAS",
    "So that of thus much that return was made;",
    "And of the third part of the Persian ships",
    "There was the venture summed and satisfied.",
    "MERCHANT",
    "Barabas, thy ships are safe,",
    "Riding in Malta road; and all the merchants",
    "With other merchandise are safe arrived.",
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

  @tush "Tush, who amongst 'em knows not Barabas?"

  setup %{conn: conn} do
    %{conn: log_in_user(conn, user_fixture(role: :researcher)), play: play_fixture()}
  end

  defp open_page(conn, play) do
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}/text")
    lv
  end

  defp drop(lv, path, name \\ "play.docx") do
    lv
    |> file_input("#text-upload", :docx, [
      %{
        name: name,
        content: File.read!(path),
        type: "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
      }
    ])
    |> render_upload(name)

    lv
  end

  defp drop_lines(lv, lines), do: drop(lv, docx(lines))

  defp paste(lv, text) do
    lv |> form("#text-paste", text: text) |> render_submit()
    lv
  end

  defp piece(lv, text), do: element(lv, "#text-rows button", text)

  # A choice shows at once; the play it makes follows from an async task.
  defp choose(lv, kind) do
    lv |> element("#text-editor button", kind) |> render_click()
    render_async(lv)
  end

  defp tag_of(lv, text) do
    lv
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#text-rows button[data-line]")
    |> Enum.find(&(LazyHTML.text(&1) =~ text))
    |> LazyHTML.query("[data-tag]")
    |> LazyHTML.text()
    |> String.trim()
  end

  # Every file starts unfolded; folding hides runs of a dozen lines with nothing to look at.
  defp fold(lv) do
    lv |> element("#text-fold") |> render_click()
    lv
  end

  defp paragraphs(lines) do
    for line <- lines,
        do: %{
          "runs" => [%{"text" => line, "italic" => false}],
          "indent" => 0,
          "first_line" => 0,
          "align" => nil
        }
  end

  defp restore(lv, format, lines, corrections) do
    lv
    |> element("#text")
    |> render_hook("restore", %{
      "format" => format,
      "paragraphs" => paragraphs(lines),
      "corrections" => corrections
    })
  end

  defp stored(play), do: PlayContent.load_play_content(play.id)

  defp import_text(lv), do: lv |> element("#text-import") |> render_click()

  describe "a premarked file" do
    test "is read by its tags, and shown with nothing stored", %{conn: conn, play: play} do
      before = stored(play)
      lv = conn |> open_page(play) |> drop(@ejercicio)

      assert has_element?(lv, "#text-format", t("Premarked: every line as you tagged it."))
      refute has_element?(lv, "#text-rows [data-fold]")
      assert has_element?(lv, "#text-fold[checked]")
      refute has_element?(lv, "#text-format button")
      assert has_element?(lv, "#text-rows button", "Será remedio casarte.")
      assert has_element?(lv, "#text-summary", "RICARDO")
      assert has_element?(lv, "#text-summary", t("No warnings."))
      refute has_element?(lv, "#text-rows [data-warning]")
      refute has_element?(lv, "#text-rows [data-doubt]")
      assert stored(play) == before
    end

    test "can be pasted", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.")

      assert has_element?(lv, "#text-rows button", "Uno.")
      assert has_element?(lv, "#text-format", n("1 tag", "%{count} tags", 3))
    end

    test "shows each warning on the row of its line", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste(Enum.join(@every_kind, "\n"))

      for line <- 2..9 do
        assert has_element?(lv, "#text-rows [data-line='#{line}'][data-warning]"), "line #{line}"
      end

      refute has_element?(lv, "#text-rows [data-line='1'][data-warning]")
    end

    test "an untagged line is a warning, opened with the rules' kind, and a kind settles it",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.\nEnter BARABAS.")

      lv |> element("#text-next") |> render_click()
      assert has_element?(lv, "#text-editor", t("A line with no tag, stored as unrecognised"))
      assert has_element?(lv, "#text-editor button[aria-pressed=true]", t("stage direction"))

      lv |> element("#text-fine") |> render_click()
      refute has_element?(lv, "#text-rows [data-warning]")
      assert has_element?(lv, "#text-summary", t("No warnings."))
    end

    test "a warning It is fine settles is no longer counted", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{e}Escena 2\n{p}FEBO {v}Uno.")
      assert has_element?(lv, "#text-summary", n("1 warning", "%{count} warnings", 1))

      lv |> element("#text-next") |> render_click()
      assert has_element?(lv, "#text-editor", t("A scene with nothing but its heading"))
      lv |> element("#text-fine") |> render_click()

      assert has_element?(lv, "#text-summary", t("No warnings."))
      refute has_element?(lv, "#text-rows [data-warning]")
    end

    test "a final part with no initial part offers to make the verse before it one",
         %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> paste(
          "{e}Escena 1\n{p}FEBO {v}But who comes here?\n{p}RICARDO {tf}Thy ships are safe."
        )

      piece(lv, "Thy ships are safe.") |> render_click()

      assert has_element?(
               lv,
               "#text-editor",
               t("A middle or final part with no initial part before it")
             )

      lv |> element("#text-fix") |> render_click()
      render_async(lv)
      refute has_element?(lv, "#text-rows [data-warning]")
    end

    test "italics show as words, not as their markers", %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> paste(
          "{e}Escena 1\n{p}<<FEBO>> {v}But <<who>> comes here?\n{p}RICARDO {tf}Thy ships are safe."
        )

      assert has_element?(lv, "#text-summary li", "FEBO")
      refute has_element?(lv, "#text-summary li", "<<")

      piece(lv, "Thy ships are safe.") |> render_click()

      assert has_element?(
               lv,
               "#text-fix",
               t("Make “%{words}” the initial part", words: "But who comes here?")
             )
    end

    test "closing words with more of the act after them, and a text with no row, say so",
         %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> paste("{a}ACT V\n{e}Scene 1\n{p}KING {v}Farewell.\n{e}THE END\nPrinted at London.")

      piece(lv, "THE END") |> render_click()

      assert has_element?(
               lv,
               "#text-editor",
               t("Closing words with more of the act after them, stored as unrecognised")
             )

      lv = conn |> open_page(play) |> paste("{e}Escena 1")
      piece(lv, "Escena 1") |> render_click()

      assert has_element?(
               lv,
               "#text-editor",
               t("Nothing under a heading: there is no text to import")
             )

      assert has_element?(lv, "#text-import[disabled]")
    end

    test "a line the database refuses is an error and disables the import",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno <stage>dos.")

      assert has_element?(lv, "#text-rows [data-line='1'][data-error]")
      assert has_element?(lv, "#text-import[disabled]")
    end

    test "an error is counted with the warnings and walked with Next", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno <stage>dos.")

      assert has_element?(lv, "#text-summary", t("1 warning"))
      refute has_element?(lv, "#text-summary", t("No warnings."))

      lv |> element("#text-next") |> render_click()
      assert render(lv) =~ t("Markup Playcode cannot store: correct it to import")
    end

    test "a text with an error is not imported, nor its review logged", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("Escena 1\nFEBO\nUno <stage>dos.")

      lv |> element("#text") |> render_hook("import", %{})

      assert stored(play) == []
      assert ActivityLog.list_entries(play_id: play.id) == []
    end

    test "an empty text shows nothing and cannot be imported", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("  \n\n ")

      refute has_element?(lv, "#text-rows button")
      refute has_element?(lv, "#text-import")
    end

    test "is imported, replacing the text, and the page returns to the play",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop(@ejercicio)
      import_text(lv)
      assert_push_event(lv, "text:clear", %{})

      flash = assert_redirect(lv, ~p"/admin/plays/#{play.id}")
      assert flash["info"] == t("Content imported successfully.")

      {:ok, _preview, html} = live(conn, ~p"/plays/#{play.code}")
      assert html =~ "Entran Febo y Ricardo."
      names = play.id |> PlayContent.list_characters() |> Enum.map(& &1.name)
      assert "FEBO" in names and "RICARDO" in names
      assert ActivityLog.list_entries(play_id: play.id) == []
    end

    test "is refused once the play is complete, even with the page open",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.")
      {:ok, _play} = Catalogue.update_play(play, %{is_complete: true})

      assert import_text(lv) =~ t("A complete play's text is not replaced from Word.")
      assert stored(play) == []
    end

    test "an unrecognised line is imported, for review in the content editor",
         %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> paste("PROLOGUE\n{e}Escena 1\n{p}FEBO  {v}Hello.\nTHE SCENE: SMITHFIELD")

      import_text(lv)

      {:ok, editor, _html} = live(conn, ~p"/admin/plays/#{play.id}/content")
      editor |> element("nav[aria-label='Editor tabs'] button", t("Structure")) |> render_click()

      assert editor |> element("button", "Escena 1") |> render_click() =~ "THE SCENE: SMITHFIELD"
    end
  end

  describe "the reading view" do
    defp numbered?(lv, id, number),
      do: has_element?(lv, "#row-#{id} [data-reading] [data-number]", number)

    test "prints each row as the play page does, numbered as the import would number it",
         %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> paste(
          "{e}Escena 1\n{ac}Entra Febo.\n{p}FEBO {v}Uno.\n{v}Dos.\n{p}RICARDO {ti}Tres,\n{p}FEBO {tf}cuatro.\nSin marca"
        )

      assert numbered?(lv, 4, "2")
      assert numbered?(lv, 6, "3")
      assert has_element?(lv, "#row-8 [data-reading] [data-lead]", "Tres,")
      refute numbered?(lv, 8, "4")
      assert has_element?(lv, "#row-2 [data-reading] [data-speaker]", "FEBO")
      assert has_element?(lv, "#text-rows [data-reading]", t("no tag: stored as unrecognised"))
    end

    test "numbers again after a review", %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> paste("{e}Escena 1\n{p}FEBO {v}Uno,\n{p}RICARDO {v}dos.\n{v}Tres.")

      assert numbered?(lv, 5, "3")

      piece(lv, "Uno,") |> render_click()
      choose(lv, t("initial part"))
      piece(lv, "dos.") |> render_click()
      choose(lv, t("final part"))

      assert numbered?(lv, 5, "2")
    end

    test "is a tab of its own on a narrow screen, which opens on the review",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.")

      assert has_element?(lv, "#text-panes button[aria-pressed=true]", t("Review"))
      lv |> element("#text-panes button", t("Reading view")) |> render_click()
      assert has_element?(lv, "#text-panes button[aria-pressed=true]", t("Reading view"))
    end
  end

  describe "going through a long play" do
    @long ["{e}Escena 1", "{p}FEBO"] ++
            for(n <- 1..15, do: "{v}Verso #{n}") ++
            ["Sin marca"] ++ for(n <- 16..30, do: "{v}Verso #{n}")

    defp row(lv, text), do: element(lv, "#text-rows [data-reading]", text)

    test "Go to names each scene by its act and number, with what is left to look at in each",
         %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> paste(
          "{e}Prólogo\n{p}FEBO {v}Cero.\n{a}Acto I\n{e}Escena 1\n{p}FEBO {v}Uno.\nSin marca\n" <>
            "{e}Escena 2\n{p}FEBO {v}Dos.\n{a}Acto II\n{e}ESCENA PRIMERA\n{p}FEBO {v}Tres."
        )

      assert chips(lv) == ["Prólogo", "I", "I.1 1", "I.2", "II", "II.1"]

      lv |> element("#text-goto button", "I.2") |> render_click()
      assert has_element?(lv, "#text-editor code", "{e}Escena 2")

      choose(lv, t("verse"))
      assert chips(lv) == ["Prólogo", "I", "I.1 1", "II", "II.1"]
    end

    test "Next goes on from the line last opened, after the editor is closed",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\nUno\nDos\nTres")

      lv |> element("#text-next") |> render_click()
      lv |> element("#text-next") |> render_click()
      assert has_element?(lv, "#text-editor code", "Dos")

      lv |> element("#text-close") |> render_click()
      lv |> element("#text-next") |> render_click()
      assert has_element?(lv, "#text-editor code", "Tres")
    end

    test "Go to keeps a prologue's and an epilogue's words: they are not acts",
         %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> paste(
          "{a}The Prologue\n{p}FEBO {v}Cero.\n{e}[I.i]\n{p}FEBO {v}Uno.\n" <>
            "{a}Acto I\n{e}Escena 1\n{p}FEBO {v}Dos.\n{a}Epilogue\n{p}FEBO {v}Fin."
        )

      assert chips(lv) == ["The Prologue", "[I.i]", "I", "I.1", "Epilogue"]
    end

    defp chips(lv) do
      lv
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#text-goto button")
      |> Enum.map(&(&1 |> LazyHTML.text() |> String.split() |> Enum.join(" ")))
    end

    # Since 2026-11-29 a bookmark is made from the open line, with a reason: a star on every
    # line was noise, and a list of marks with no reason did not say what each was for.
    test "a bookmark is made from the open line, with a reason, kept, listed and jumped to",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{a}Acto I\n{e}Escena 1\n{p}FEBO {v}Uno.\n{v}Dos.")
      refute has_element?(lv, "#text-rows [data-bookmark]")

      piece(lv, "Dos.") |> render_click()
      lv |> element("#text-bookmark") |> render_click()
      lv |> form("#text-bookmark-note", note: " mirar la edición de 1633 ") |> render_submit()

      assert has_element?(lv, "#row-4[data-bookmark]", "mirar la edición de 1633")
      refute lv |> element("#row-3") |> render() =~ "★"

      assert_push_event(lv, "text:keep", %{
        bookmarks: [%{id: 4, text: "Dos.", note: "mirar la edición de 1633"}]
      })

      assert has_element?(lv, "#text-bookmarks button", "Acto I · Escena 1")
      assert has_element?(lv, "#text-bookmarks button", "mirar la edición de 1633")

      lv |> element("#text-close") |> render_click()
      render_hook(lv, "next_bookmark", %{})
      assert has_element?(lv, "#text-editor code", "{v}Dos.")
    end

    test "a bookmark needs no reason, and the same button takes it away",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.")

      piece(lv, "Uno.") |> render_click()
      lv |> element("#text-bookmark") |> render_click()
      lv |> form("#text-bookmark-note", note: "") |> render_submit()
      assert has_element?(lv, "#row-2[data-bookmark]")

      lv |> element("#text-bookmark") |> render_click()
      refute has_element?(lv, "#row-2[data-bookmark]")
      refute has_element?(lv, "#text-bookmark-note")
    end

    test "a new text starts with no bookmarks", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.")
      piece(lv, "Uno.") |> render_click()
      lv |> element("#text-bookmark") |> render_click()
      lv |> form("#text-bookmark-note", note: "") |> render_submit()

      paste(lv, "{e}Escena 1\n{p}RICARDO {v}Otro.")

      assert_push_event(lv, "text:keep", %{corrections: [], bookmarks: []})
    end

    test "a bookmark comes back with the review and its reason, unless its piece changed",
         %{conn: conn, play: play} do
      lv = open_page(conn, play)

      lv
      |> element("#text")
      |> render_hook("restore", %{
        "format" => "premarked",
        "paragraphs" => paragraphs(["{e}Escena 1", "{p}FEBO {v}Uno.", "{v}Dos."]),
        "corrections" => [],
        "bookmarks" => [
          %{"id" => 3, "text" => "Dos.", "note" => "ver el verso"},
          %{"id" => 2, "text" => "Otro."},
          %{"id" => -1, "text" => "Dos."},
          %{"id" => 1, "text" => "FEBO", "note" => 7},
          %{"id" => "x"}
        ]
      })

      assert has_element?(lv, "#row-3[data-bookmark]", "ver el verso")
      refute has_element?(lv, "#row-2[data-bookmark]")
    end

    test "act, scene and the aside's mark wait behind more, unless the line is a heading",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.")

      piece(lv, "Uno.") |> render_click()
      assert has_element?(lv, "#text-more[hidden] [data-kind=act]")
      refute has_element?(lv, "#text-more[hidden] [data-kind=stage]")

      piece(lv, "Escena 1") |> render_click()
      assert has_element?(lv, "#text-more [data-kind=act]")
      refute has_element?(lv, "#text-more[hidden]")
    end

    test "a long run with nothing to look at folds, and opens with a click",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste(Enum.join(@long, "\n")) |> fold()

      assert has_element?(
               lv,
               "#text-rows button",
               n("… 1 line with no doubt", "… %{count} lines with no doubt", 12)
             )

      assert has_element?(
               lv,
               "#text-rows button",
               n("… 1 line with no doubt", "… %{count} lines with no doubt", 13)
             )

      refute has_element?(row(lv, "Verso 5"))
      assert has_element?(row(lv, "Verso 14"))

      lv
      |> element(
        "#text-rows button",
        n("… 1 line with no doubt", "… %{count} lines with no doubt", 12)
      )
      |> render_click()

      assert has_element?(row(lv, "Verso 5"))
    end

    test "a line just reviewed stays in view, so a review does not fold the play again",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste(Enum.join(@long, "\n")) |> fold()

      lv |> element("#text-next") |> render_click()
      choose(lv, t("verse"))

      assert has_element?(piece(lv, "Sin marca"))
    end

    test "a bookmarked line is not folded, and every line can be shown",
         %{conn: conn, play: play} do
      lv = open_page(conn, play)

      lv
      |> element("#text")
      |> render_hook("restore", %{
        "format" => "premarked",
        "paragraphs" => paragraphs(@long),
        "corrections" => [],
        "bookmarks" => [%{"id" => 25, "text" => "Verso 23"}]
      })

      fold(lv)
      assert has_element?(row(lv, "Verso 23"))
      refute has_element?(row(lv, "Verso 8"))

      lv |> element("#text-fold") |> render_click()
      refute has_element?(lv, "#text-rows [data-fold]")
      assert has_element?(row(lv, "Verso 8"))
    end
  end

  describe "a file typed with no tags" do
    test "starts with every line shown: a line the rules are sure of can still be wrong",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)

      assert has_element?(lv, "#text-fold[checked]")
      refute has_element?(lv, "#text-rows [data-fold]")
    end

    test "is read by the rules, its doubts marked, and kept in the browser",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)

      assert has_element?(lv, "#text-format", t("No tags: Playcode tagged it with its rules."))
      refute has_element?(lv, "#text-format button")
      assert has_element?(lv, "#text-rows button", "So that of thus much that return was made;")
      assert has_element?(lv, "#text-summary", n("1 doubt", "%{count} doubts", 2))

      assert has_element?(
               lv,
               "#text-summary",
               t(
                 "Only the rules have read this text: what carries no doubt is not checked, so read the play through."
               )
             )

      assert piece(lv, @tush) |> render() =~ t("Doubt:")
      refute piece(lv, "So that of thus much") |> render() =~ t("Doubt:")

      assert_push_event(lv, "text:keep", %{
        format: :unmarked,
        paragraphs: [_ | _],
        corrections: []
      })
    end

    test "a click on a piece opens it with the line as typed and why it is proposed",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)

      piece(lv, "I go.") |> render_click()

      assert has_element?(lv, "#text-editor", t("final part"))

      assert has_element?(
               lv,
               "#text-editor",
               t("with the verse before it makes the measure of one verse: does it continue it?")
             )

      assert has_element?(lv, "#text-editor code", "I go.")
    end

    test "a piece without doubt opens too, and Close shuts it", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)

      piece(lv, "So that of thus much") |> render_click()
      assert has_element?(lv, "#text-editor", t("verse"))

      lv |> element("#text-close") |> render_click()
      refute has_element?(lv, "#text-editor")
    end

    test "choosing a kind settles the doubt and opens the next one", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)

      lv |> element("#text-next") |> render_click()
      assert has_element?(lv, "#text-editor code", @tush)

      choose(lv, t("prose"))

      assert has_element?(lv, "#text-editor code", "I go.")
      assert has_element?(lv, "#text-summary", n("1 doubt", "%{count} doubts", 1))
      refute piece(lv, @tush) |> render() =~ t("Doubt:")

      assert_push_event(lv, "text:keep", %{
        corrections: [%{text: @tush, kind: :pr, reviewed: true}]
      })
    end

    test "each line shows its tag beside its words, a doubt with a question mark",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)

      assert tag_of(lv, "MERCHANT") == "P"
      assert tag_of(lv, "So that of thus much") == "V"
      assert tag_of(lv, @tush) == "?TI"
    end

    test "a line a premarked file left untagged shows the rules' guess with a question mark",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("ACTO PRIMERO\n{e}Escena 1\n{p}FEBO {v}Uno.")

      assert tag_of(lv, "ACTO PRIMERO") == "?A"
      assert tag_of(lv, "Escena 1") == "E"
    end

    test "a choice says what it changed, and how many line numbers moved",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.\n{v}Dos.\n{v}Tres.")

      piece(lv, "Uno.") |> render_click()
      choose(lv, t("prose"))

      assert tag_of(lv, "Uno.") == "PR"

      assert has_element?(
               lv,
               "#text-said",
               t("Line %{line}: %{from} became %{to}.", line: 2, from: t("verse"), to: t("prose"))
             )

      assert has_element?(
               lv,
               "#text-said",
               n("1 line number changed.", "%{count} line numbers changed.", 2)
             )

      assert has_element?(lv, "#text-rows [data-reading] [data-number]", ~r/^\s*1\s*$/)
      assert has_element?(lv, "#text-rows [data-changed]", "Dos.")
      assert has_element?(lv, "#text-rows [data-changed]", "Uno.")
      refute has_element?(lv, "#text-rows [data-changed]", "FEBO")
    end

    test "It is fine confirms the proposal", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)

      lv |> element("#text-next") |> render_click()
      lv |> element("#text-fine") |> render_click()

      assert has_element?(lv, "#text-summary", n("1 doubt", "%{count} doubts", 1))
      assert has_element?(lv, "#text-editor code", "I go.")
    end

    test "words can be marked as said aside, and the import stores them so",
         %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)

      piece(lv, "Go tell 'em") |> render_click()
      lv |> element("#text-aside") |> render_click()
      render_async(lv)
      import_text(lv)

      {:ok, public, _html} = live(conn, ~p"/plays/#{play.code}")
      assert has_element?(public, ".verse-line .aside", "Go tell 'em the Jew of Malta")
      refute has_element?(public, ".verse-line .aside", @tush)
    end

    test "punctuation after an aside in parentheses stays on the aside's verse",
         %{conn: conn, play: play} do
      aside = "(And that, too, at the urgence of some friends):"
      lines = List.insert_at(@scene, 4, aside)
      lv = conn |> open_page(play) |> drop_lines(lines)

      texts =
        lv
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#text-rows [data-line] > span:last-child")
        |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))

      refute ":" in texts
      import_text(lv)

      {:ok, public, _html} = live(conn, ~p"/plays/#{play.code}")
      assert has_element?(public, ".verse-line .aside", "(And that, too")
      assert has_element?(public, ".verse-line", "friends):")
      refute has_element?(public, ".verse-line .aside", "friends):")
    end

    test "a review kept in the browser comes back", %{conn: conn, play: play} do
      lv = open_page(conn, play)
      refute has_element?(lv, "#text-rows")

      restore(lv, "unmarked", @scene, [
        %{"id" => 22, "text" => "I go.", "kind" => "pr", "aside" => false, "reviewed" => true}
      ])

      assert has_element?(lv, "#text-rows button", "So that of thus much")
      refute piece(lv, "I go.") |> render() =~ t("Doubt:")
      assert has_element?(lv, "#text-summary", n("1 doubt", "%{count} doubts", 1))
    end

    test "malformed restore data and an id out of range change nothing",
         %{conn: conn, play: play} do
      lv = open_page(conn, play)

      for bad <- [
            %{"format" => "unmarked", "paragraphs" => "x", "corrections" => []},
            %{"format" => "unmarked", "paragraphs" => [%{"runs" => "x"}], "corrections" => []},
            %{
              "format" => "unmarked",
              "paragraphs" => paragraphs(@scene),
              "corrections" => [%{"id" => "1"}]
            },
            %{"format" => "tei", "paragraphs" => paragraphs(@scene), "corrections" => []},
            %{"paragraphs" => paragraphs(@scene), "corrections" => []},
            %{}
          ] do
        lv |> element("#text") |> render_hook("restore", bad)
      end

      refute has_element?(lv, "#text-rows")

      drop_lines(lv, @scene)
      html = render(lv)

      for id <- ["9999", "-1", "x", nil] do
        render_hook(lv, "open", %{"id" => id})
      end

      render_hook(lv, "choose", %{"kind" => "verse"})
      render_hook(lv, "choose", %{"kind" => "stanza"})
      render_hook(lv, "fix", %{})
      assert render(lv) == html
    end

    test "is imported with its review logged", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> drop_lines(@scene)
      lv |> element("#text-next") |> render_click()
      choose(lv, t("prose"))

      import_text(lv)
      assert_redirect(lv, ~p"/admin/plays/#{play.id}")

      {:ok, _public, html} = live(conn, ~p"/plays/#{play.code}")
      assert html =~ "Enter BARABAS in his counting-house."

      assert [entry] = ActivityLog.list_entries(play_id: play.id)
      assert entry.action == "review"

      assert %{"doubted" => 2, "doubted_corrected" => 1, "corrections" => [correction]} =
               entry.metadata

      assert correction == %{
               "from" => "vi",
               "to" => "pr",
               "doubted" => true,
               "reasons" => ["next_may_continue"]
             }
    end

    test "what comes before the first heading is front matter, never a doubt",
         %{conn: conn, play: play} do
      lv =
        conn
        |> open_page(play)
        |> drop_lines(["THE JEW OF MALTA", "Christopher Marlowe" | @scene])

      assert has_element?(lv, "#text-front-matter button", "Christopher Marlowe")
      assert has_element?(lv, "#text-summary", n("1 doubt", "%{count} doubts", 2))
    end
  end

  test "a review the old pages kept is read once, either kind", %{conn: conn, play: play} do
    lv = open_page(conn, play)

    lv
    |> element("#text")
    |> render_hook("restore", %{
      "paragraphs" => paragraphs(@scene),
      "corrections" => [],
      "format" => "unmarked"
    })

    assert has_element?(lv, "#text-summary", n("1 doubt", "%{count} doubts", 2))

    lv |> element("#text") |> render_hook("paste", %{"text" => "{e}Escena 1\n{p}FEBO {v}Uno."})
    assert has_element?(lv, "#text-rows button", "Uno.")
  end

  test "a file that is not a .docx is refused, saying why", %{conn: conn, play: play} do
    lv = open_page(conn, play)

    lv
    |> file_input("#text-upload", :docx, [
      %{name: "play.doc", content: "old Word", type: "application/msword"}
    ])
    |> render_upload("play.doc")

    assert has_element?(lv, "#text-upload [role=alert]", t("Only .docx files are accepted."))
  end

  test "a .docx whose text would unpack too large is refused, not unpacked",
       %{conn: conn, play: play} do
    path = docx_body(String.duplicate("<w:p/>", 9_000_000))
    lv = conn |> open_page(play) |> drop(path)

    assert render(lv) =~ t("The text in this .docx is too large to read.")
    refute has_element?(lv, "#text-rows")
  end

  test "the .docx is dropped on a zone named in the page's language", %{conn: conn, play: play} do
    lv = open_page(conn, play)
    assert has_element?(lv, "#text-upload label", t("Drop or choose the .docx"))
  end

  test "a complete play is sent back to its page", %{conn: conn, play: play} do
    {:ok, play} = Catalogue.update_play(play, %{is_complete: true})

    assert {:error, {:live_redirect, %{to: to, flash: flash}}} =
             live(conn, ~p"/admin/plays/#{play.id}/text")

    assert to == ~p"/admin/plays/#{play.id}"
    assert flash["error"]
  end

  test "the two pages it replaces send their visitors to it", %{conn: conn, play: play} do
    for old <- ["premarked", "unmarked"] do
      assert redirected_to(get(conn, "/admin/plays/#{play.id}/#{old}")) ==
               ~p"/admin/plays/#{play.id}/text"
    end
  end

  describe "beside the original" do
    defp translation_of(text) do
      original = play_fixture(%{"title" => "The Original"})

      {:ok, _play} =
        Playcode.Import.WordParser.import_content(
          original.id,
          Playcode.Import.WordParser.paragraphs_from_text(text)
        )

      play_fixture(%{"parent_play_id" => original.id, "relationship_type" => "traduccion"})
    end

    defp original_pane(lv) do
      lv
      |> element("#text-panes button", t("Original: %{title}", title: "The Original"))
      |> render_click()

      lv
    end

    defp beside(lv, row), do: lv |> element("#row-#{row} [data-original]") |> render()

    test "puts the original's stage directions, speakers and speeches on the rows they go with",
         %{conn: conn} do
      play =
        translation_of(
          "{A}ACT I\n{E}SCENE 1\n{AC}Enter Febo.\n{P}FEBO\n{V}One line,\n{V}two lines.\n{P}RICARDO\n{V}Three."
        )

      lv =
        conn
        |> open_page(play)
        |> paste(
          "{A}ACTO I\n{E}ESCENA 1\n{AC}Entra Febo.\n{P}FEBO\n{PR}Una línea, dos.\n{P}RICARDO\n{PR}Tres."
        )
        |> original_pane()

      assert beside(lv, 2) =~ "Enter Febo."
      assert beside(lv, 3) =~ "FEBO"
      assert beside(lv, 4) =~ "One line,"
      assert beside(lv, 4) =~ t("(%{count} lines)", count: 2)
      assert beside(lv, 6) =~ "Three."
      refute beside(lv, 6) =~ t("(%{count} lines)", count: 1)
      refute has_element?(lv, "#text-rows [data-hint]")
    end

    test "names the original's kind where the two disagree", %{conn: conn} do
      play = translation_of("{A}ACT I\n{E}SCENE 1\n{AC}Enter Febo.\n{P}FEBO\n{V}One.")

      lv =
        conn
        |> open_page(play)
        |> paste("{A}ACTO I\n{E}ESCENA 1\n{V}Entra Febo.\n{P}FEBO\n{PR}Uno.")
        |> original_pane()

      assert lv |> element("#row-2 [data-hint]") |> render() =~ t("stage direction")
      refute has_element?(lv, "#row-3 [data-hint]")
    end

    test "lines up scene by scene", %{conn: conn} do
      play =
        translation_of(
          "{A}ACT I\n{E}SCENE 1\n{AC}One.\n{AC}Two.\n{AC}Three.\n{E}SCENE 2\n{AC}Exit all."
        )

      lv =
        conn
        |> open_page(play)
        |> paste("{A}ACTO I\n{E}ESCENA 1\n{AC}Uno.\n{E}ESCENA 2\n{AC}Salen todos.")
        |> original_pane()

      assert beside(lv, 4) =~ "Exit all."
    end

    test "is offered only for a play that names its original", %{conn: conn, play: play} do
      lv = conn |> open_page(play) |> paste("{e}Escena 1\n{p}FEBO {v}Uno.")
      refute has_element?(lv, "#text-panes button", "Original")
    end
  end

  describe "the play's page" do
    test "links to it while the play is a draft", %{conn: conn, play: play} do
      {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")
      assert has_element?(lv, ~s(a[href="/admin/plays/#{play.id}/text"]))
      refute has_element?(lv, ~s(a[href="/admin/plays/#{play.id}/premarked"]))
    end

    test "offers no link once the play is complete", %{conn: conn, play: play} do
      {:ok, play} = Catalogue.update_play(play, %{is_complete: true})
      {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}")
      refute has_element?(lv, ~s(a[href="/admin/plays/#{play.id}/text"]))
    end
  end
end
