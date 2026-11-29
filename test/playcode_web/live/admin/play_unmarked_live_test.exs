defmodule PlaycodeWeb.Admin.PlayUnmarkedLiveTest do
  @moduledoc """
  /admin/plays/:id/unmarked: a play's .docx typed with no tags, what the rules propose for
  each piece, the review, and the hand-over to the premarked page. The rules and the
  premarked text are unmarked_text_test.exs's.
  """
  use PlaycodeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Playcode.TestFixtures
  import Playcode.ImportHelpers, only: [docx: 1]

  alias Playcode.{ActivityLog, Catalogue}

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
    {:ok, lv, _html} = live(conn, ~p"/admin/plays/#{play.id}/unmarked")
    lv
  end

  defp drop(lv, lines) do
    lv
    |> file_input("#unmarked-upload", :docx, [
      %{
        name: "play.docx",
        content: File.read!(docx(lines)),
        type: "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
      }
    ])
    |> render_upload("play.docx")

    lv
  end

  defp piece(lv, text), do: element(lv, "#unmarked-play button", text)

  defp paragraphs(lines) do
    for line <- lines,
        do: %{
          "runs" => [%{"text" => line, "italic" => false}],
          "indent" => 0,
          "first_line" => 0,
          "align" => nil
        }
  end

  test "dropping the .docx shows the play, its doubts marked, and keeps it in the browser",
       %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(@scene)

    assert has_element?(lv, "#unmarked-play button", "So that of thus much that return was made;")
    assert has_element?(lv, "#unmarked-summary", n("1 doubt", "%{count} doubts", 2))

    assert has_element?(
             lv,
             "#unmarked-summary",
             t(
               "Only the rules have read this text: what carries no doubt is not checked, so read the play through."
             )
           )

    assert piece(lv, @tush) |> render() =~ t("Doubt:")
    refute piece(lv, "So that of thus much") |> render() =~ t("Doubt:")

    assert_push_event(lv, "unmarked:keep", %{paragraphs: [_ | _], corrections: []})
  end

  test "a click on a piece opens it with the line as typed and why it is proposed",
       %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(@scene)

    piece(lv, "I go.") |> render_click()

    assert has_element?(lv, "#unmarked-editor", t("final part"))

    assert has_element?(
             lv,
             "#unmarked-editor",
             t("with the verse before it makes the measure of one verse: does it continue it?")
           )

    assert has_element?(lv, "#unmarked-editor code", "I go.")
  end

  test "a piece without doubt opens too, and Close shuts it", %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(@scene)

    piece(lv, "So that of thus much") |> render_click()
    assert has_element?(lv, "#unmarked-editor", t("verse"))

    lv |> element("#unmarked-close") |> render_click()
    refute has_element?(lv, "#unmarked-editor")
  end

  test "choosing a kind settles the doubt and opens the next one", %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(@scene)

    lv |> element("#unmarked-next") |> render_click()
    assert has_element?(lv, "#unmarked-editor code", @tush)

    lv |> element("#unmarked-editor button", t("prose")) |> render_click()

    assert has_element?(lv, "#unmarked-editor code", "I go.")
    assert has_element?(lv, "#unmarked-summary", n("1 doubt", "%{count} doubts", 1))
    refute piece(lv, @tush) |> render() =~ t("Doubt:")

    assert_push_event(lv, "unmarked:keep", %{
      corrections: [%{text: @tush, kind: :pr, reviewed: true}]
    })
  end

  test "It is fine confirms the proposal", %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(@scene)

    lv |> element("#unmarked-next") |> render_click()
    lv |> element("#unmarked-fine") |> render_click()

    assert has_element?(lv, "#unmarked-summary", n("1 doubt", "%{count} doubts", 1))
    assert has_element?(lv, "#unmarked-editor code", "I go.")
  end

  test "words can be marked as said aside", %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(@scene)

    piece(lv, "Go tell 'em") |> render_click()
    lv |> element("#unmarked-aside") |> render_click()

    lv |> element("#unmarked-hand-over") |> render_click()
    assert_push_event(lv, "unmarked:hand_over", %{text: text})
    assert text =~ "{V}((Go tell 'em the Jew of Malta sent thee, man;))"
  end

  test "a review kept in the browser comes back", %{conn: conn, play: play} do
    lv = open_page(conn, play)
    refute has_element?(lv, "#unmarked-play")

    lv
    |> element("#unmarked")
    |> render_hook("restore", %{
      "paragraphs" => paragraphs(@scene),
      "corrections" => [
        %{"id" => 22, "text" => "I go.", "kind" => "pr", "aside" => false, "reviewed" => true}
      ]
    })

    assert has_element?(lv, "#unmarked-play button", "So that of thus much")
    refute piece(lv, "I go.") |> render() =~ t("Doubt:")
    assert has_element?(lv, "#unmarked-summary", n("1 doubt", "%{count} doubts", 1))
  end

  test "malformed restore data and an id out of range change nothing",
       %{conn: conn, play: play} do
    lv = open_page(conn, play)

    for bad <- [
          %{"paragraphs" => "x", "corrections" => []},
          %{"paragraphs" => [%{"runs" => "x"}], "corrections" => []},
          %{"paragraphs" => paragraphs(@scene), "corrections" => [%{"id" => "1"}]},
          %{}
        ] do
      lv |> element("#unmarked") |> render_hook("restore", bad)
    end

    refute has_element?(lv, "#unmarked-play")

    drop(lv, @scene)
    html = render(lv)

    for id <- ["9999", "-1", "x", nil] do
      render_hook(lv, "open", %{"id" => id})
    end

    render_hook(lv, "choose", %{"kind" => "verse"})
    render_hook(lv, "choose", %{"kind" => "stanza"})
    assert render(lv) == html
  end

  test "handing over writes the premarked text, logs the review and goes to the premarked page",
       %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(@scene)
    lv |> element("#unmarked-next") |> render_click()
    lv |> element("#unmarked-editor button", t("prose")) |> render_click()

    lv |> element("#unmarked-hand-over") |> render_click()
    assert_push_event(lv, "unmarked:hand_over", %{text: text})
    assert text =~ "{E}[I.i]\n{AC}Enter BARABAS in his counting-house.\n{P}BARABAS"
    assert text =~ "{PR}#{@tush}"

    lv |> element("#unmarked") |> render_hook("handed_over", %{})
    assert_redirect(lv, ~p"/admin/plays/#{play.id}/premarked")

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

  test "a browser that cannot keep the text is told so, and the page stays",
       %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(@scene)
    lv |> element("#unmarked-hand-over") |> render_click()

    assert lv |> element("#unmarked") |> render_hook("hand_over_failed", %{}) =~
             t("This browser could not keep the text: the review stays here.")

    assert ActivityLog.list_entries(play_id: play.id) == []
  end

  test "what comes before the first heading is front matter, never a doubt",
       %{conn: conn, play: play} do
    lv = conn |> open_page(play) |> drop(["THE JEW OF MALTA", "Christopher Marlowe" | @scene])

    assert has_element?(lv, "#unmarked-front-matter button", "Christopher Marlowe")
    assert has_element?(lv, "#unmarked-summary", n("1 doubt", "%{count} doubts", 2))
  end

  test "a file that is not a .docx is refused, saying why", %{conn: conn, play: play} do
    lv = open_page(conn, play)

    lv
    |> file_input("#unmarked-upload", :docx, [
      %{name: "play.doc", content: "old Word", type: "application/msword"}
    ])
    |> render_upload("play.doc")

    assert has_element?(lv, "#unmarked-upload [role=alert]", t("Only .docx files are accepted."))
  end

  test "a complete play is sent back to its page", %{conn: conn, play: play} do
    {:ok, play} = Catalogue.update_play(play, %{is_complete: true})

    assert {:error, {:live_redirect, %{to: to, flash: flash}}} =
             live(conn, ~p"/admin/plays/#{play.id}/unmarked")

    assert to == ~p"/admin/plays/#{play.id}"
    assert flash["error"]
  end

  test "the play's page and the premarked page link to it", %{conn: conn, play: play} do
    for path <- [~p"/admin/plays/#{play.id}", ~p"/admin/plays/#{play.id}/premarked"] do
      {:ok, lv, _html} = live(conn, path)
      assert has_element?(lv, ~s(a[href="/admin/plays/#{play.id}/unmarked"])), path
    end
  end
end
