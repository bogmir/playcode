defmodule PlaycodeWeb.ReloadAfterDeploy do
  @moduledoc """
  Reloads a page that reconnects after a deploy with the old JavaScript and CSS, so its
  scripts match the markup the new server sends. A review in Text from Word survives it:
  the browser keeps it.
  """
  import Phoenix.LiveView

  def on_mount(:default, _params, _session, socket) do
    if static_changed?(socket),
      do: {:cont, attach_hook(socket, :reload, :handle_params, &reload/3)},
      else: {:cont, socket}
  end

  defp reload(_params, uri, socket), do: {:halt, redirect(socket, external: uri)}
end
