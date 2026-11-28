defmodule PlaycodeWeb.Admin.PlayTextController do
  @moduledoc "The premarked and unmarked text pages became one, Text from Word."
  use PlaycodeWeb, :controller

  def show(conn, %{"id" => id}), do: redirect(conn, to: ~p"/admin/plays/#{id}/text")
end
