defmodule PlaycodeWeb.ReloadAfterDeployTest do
  @moduledoc """
  A page open across a deploy reconnects to the new server with the old JavaScript and CSS:
  it shows new markup that its scripts do not know (a button that does nothing). It reloads
  itself instead, where it is.
  """
  # The endpoint's asset manifest is shared by every test running at the same time.
  use PlaycodeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup do
    before = PlaycodeWeb.Endpoint.config(:cache_static_manifest_latest)

    Phoenix.Config.put(PlaycodeWeb.Endpoint, :cache_static_manifest_latest, %{
      "assets/js/app.js" => "assets/js/app-0ne.js"
    })

    on_exit(fn ->
      Phoenix.Config.put(PlaycodeWeb.Endpoint, :cache_static_manifest_latest, before)
    end)
  end

  defp tracking(conn, script),
    do: put_connect_params(conn, %{"_track_static" => ["http://localhost/#{script}"]})

  test "a page whose scripts a deploy replaced reloads itself", %{conn: conn} do
    assert {:error, {:redirect, %{to: "http://www.example.com/users/log-in?invite=1"}}} =
             conn |> tracking("assets/js/app-01d.js") |> live(~p"/users/log-in?invite=1")
  end

  test "a page with the current scripts stays", %{conn: conn} do
    assert {:ok, _lv, _html} =
             conn |> tracking("assets/js/app-0ne.js") |> live(~p"/users/log-in")
  end
end
