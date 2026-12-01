defmodule PlaycodeWeb.Admin.PlaySourcesLive do
  @moduledoc """
  /admin/plays/:id/sources: the printed sources the edition was made from.
  """

  use PlaycodeWeb, :live_view

  alias Playcode.Catalogue
  alias Playcode.Catalogue.PlaySource
  alias PlaycodeWeb.Admin.LiveHelpers
  alias PlaycodeWeb.Components.PlayText
  alias PlaycodeWeb.PlayLabels

  # The form's own fields: the browser could add `play_id`, which the changeset casts, and move
  # the row into another play (CLAUDE.md, *Access control*).
  @editable ~w(title author editor editor_role canon60_editor note publisher pub_place pub_date
               language distributor)

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    play = Catalogue.get_play!(id)
    sources = Catalogue.list_play_sources(play.id)

    {:ok,
     socket
     |> assign(:page_title, "#{play.title} — #{gettext("Sources")}")
     |> assign(:play, play)
     |> assign(:sources, sources)
     |> assign(:editing_source, nil)
     |> assign(:source_form, nil)
     |> assign(:play_context, %{play: play, active_tab: :sources})}
  end

  @impl true
  def handle_event("new_source", _, socket) do
    play = socket.assigns.play
    next_pos = length(socket.assigns.sources)

    changeset =
      Catalogue.change_play_source(%PlaySource{play_id: play.id, position: next_pos})

    {:noreply,
     socket
     |> assign(:editing_source, :new)
     |> assign(:source_form, to_form(changeset))}
  end

  def handle_event("edit_source", %{"id" => id}, socket) do
    case Catalogue.get_play_source(socket.assigns.play.id, id) do
      nil ->
        {:noreply, gone(socket)}

      source ->
        {:noreply,
         socket
         |> assign(:editing_source, source)
         |> assign(:source_form, to_form(Catalogue.change_play_source(source)))}
    end
  end

  def handle_event("cancel_edit", _, socket) do
    {:noreply,
     socket
     |> assign(:editing_source, nil)
     |> assign(:source_form, nil)}
  end

  def handle_event("validate_source", %{"play_source" => params}, socket) do
    changeset =
      case socket.assigns.editing_source do
        :new ->
          %PlaySource{play_id: socket.assigns.play.id}
          |> Catalogue.change_play_source(params)
          |> Map.put(:action, :validate)

        source ->
          source
          |> Catalogue.change_play_source(params)
          |> Map.put(:action, :validate)
      end

    {:noreply, assign(socket, :source_form, to_form(changeset))}
  end

  def handle_event("save_source", %{"play_source" => params}, socket) do
    params = Map.take(params, @editable)

    case socket.assigns.editing_source do
      :new ->
        params = Map.put(params, "play_id", socket.assigns.play.id)

        case Catalogue.create_play_source(params) do
          {:ok, source} ->
            LiveHelpers.log_activity(socket, "create", "source", source.id, %{title: source.title})

            sources = Catalogue.list_play_sources(socket.assigns.play.id)

            {:noreply,
             socket
             |> assign(:sources, sources)
             |> assign(:editing_source, nil)
             |> assign(:source_form, nil)
             |> put_flash(:info, gettext("Source added."))}

          {:error, changeset} ->
            {:noreply, assign(socket, :source_form, to_form(changeset))}
        end

      source ->
        case Catalogue.update_play_source(source, params) do
          {:ok, updated} ->
            LiveHelpers.log_activity(socket, "update", "source", updated.id, %{
              title: updated.title
            })

            sources = Catalogue.list_play_sources(socket.assigns.play.id)

            {:noreply,
             socket
             |> assign(:sources, sources)
             |> assign(:editing_source, nil)
             |> assign(:source_form, nil)
             |> put_flash(:info, gettext("Source updated."))}

          {:error, changeset} ->
            {:noreply, assign(socket, :source_form, to_form(changeset))}
        end
    end
  end

  def handle_event("delete_source", %{"id" => id}, socket) do
    case Catalogue.get_play_source(socket.assigns.play.id, id) do
      nil -> {:noreply, gone(socket)}
      source -> {:noreply, delete_source(socket, source)}
    end
  end

  defp delete_source(socket, source) do
    {:ok, _} = Catalogue.delete_play_source(source)

    LiveHelpers.log_activity(socket, "delete", "source", source.id, %{title: source.title})

    socket
    |> assign(:sources, Catalogue.list_play_sources(socket.assigns.play.id))
    |> put_flash(:info, gettext("Source deleted."))
  end

  # The source the event named is not this play's: see LiveHelpers.put_gone_flash/1.
  defp gone(socket) do
    socket
    |> assign(:sources, Catalogue.list_play_sources(socket.assigns.play.id))
    |> LiveHelpers.put_gone_flash()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.page>
      <.page_header>
        {gettext("Bibliographic Sources")}
        <:subtitle>
          {gettext("Manage the bibliographic sources for this play.")}
        </:subtitle>
        <:actions>
          <button
            :if={@editing_source == nil}
            phx-click="new_source"
            class="btn btn-primary btn-sm gap-1"
          >
            <.icon name="hero-plus-mini" class="size-4" /> {gettext("Add source")}
          </button>
        </:actions>
      </.page_header>

      <.card
        :if={@source_form}
        title={if @editing_source == :new, do: gettext("New source"), else: gettext("Edit source")}
      >
        <.form
          for={@source_form}
          id="source-form"
          phx-change="validate_source"
          phx-submit="save_source"
        >
          <div class="grid grid-cols-1 gap-4 md:grid-cols-2">
            <div>
              <label class="label" for={@source_form[:title].id}>
                <span class="label-text font-medium">{gettext("Title")}</span>
              </label>
              <.input field={@source_form[:title]} type="text" />
            </div>
            <div>
              <label class="label" for={@source_form[:author].id}>
                <span class="label-text font-medium">{gettext("Author")}</span>
              </label>
              <.input field={@source_form[:author]} type="text" />
            </div>
            <div>
              <label class="label" for={@source_form[:editor].id}>
                <span class="label-text font-medium">{gettext("Editor")}</span>
              </label>
              <.input field={@source_form[:editor]} type="text" />
            </div>
            <div>
              <label class="label" for={@source_form[:editor_role].id}>
                <span class="label-text font-medium">{gettext("Editor role")}</span>
              </label>
              <.input
                field={@source_form[:editor_role]}
                type="select"
                options={PlayLabels.editor_role_options(@source_form[:editor_role].value)}
              />
            </div>
            <div>
              <label class="label" for={@source_form[:canon60_editor].id}>
                <span class="label-text font-medium">{gettext("CANON 60 editor")}</span>
              </label>
              <.input field={@source_form[:canon60_editor]} type="text" />
            </div>
            <div>
              <label class="label" for={@source_form[:language].id}>
                <span class="label-text font-medium">{gettext("Language")}</span>
              </label>
              <.input
                field={@source_form[:language]}
                type="select"
                options={PlayLabels.source_language_options(@source_form[:language].value)}
              />
            </div>
            <div>
              <label class="label" for={@source_form[:publisher].id}>
                <span class="label-text font-medium">{gettext("Publisher")}</span>
              </label>
              <.input field={@source_form[:publisher]} type="text" />
            </div>
            <div>
              <label class="label" for={@source_form[:pub_place].id}>
                <span class="label-text font-medium">{gettext("Place")}</span>
              </label>
              <.input field={@source_form[:pub_place]} type="text" />
            </div>
            <div>
              <label class="label" for={@source_form[:pub_date].id}>
                <span class="label-text font-medium">{gettext("Date")}</span>
              </label>
              <.input field={@source_form[:pub_date]} type="text" />
            </div>
          </div>
          <div class="mt-4">
            <label class="label" for={@source_form[:note].id}>
              <span class="label-text font-medium">{gettext("Reference / citation")}</span>
            </label>
            <.input field={@source_form[:note]} type="textarea" rows="3" />
            <p class="mt-1 text-xs text-base-content/70">
              {gettext("Mark italics «<<like this>>», as in FileMaker.")}
            </p>
          </div>
          <div class="mt-4">
            <label class="label" for={@source_form[:distributor].id}>
              <span class="label-text font-medium">{gettext("Provenance")}</span>
            </label>
            <.input
              field={@source_form[:distributor]}
              type="text"
              placeholder={gettext("Where the digital text came from: Gallica, Canon 60…")}
            />
          </div>
          <div class="mt-4 flex gap-2 justify-end">
            <button type="button" phx-click="cancel_edit" class="btn btn-ghost btn-sm">
              {gettext("Cancel")}
            </button>
            <button type="submit" class="btn btn-primary btn-sm">
              {gettext("Save")}
            </button>
          </div>
        </.form>
      </.card>

      <.empty_state :if={@sources == [] && @source_form == nil} icon="hero-book-open">
        {gettext("No bibliographic sources yet.")}
        <:action>
          <button phx-click="new_source" class="btn btn-outline btn-sm">
            {gettext("Add the first source")}
          </button>
        </:action>
      </.empty_state>

      <.card
        :for={source <- @sources}
        id={"source-#{source.id}"}
        title={source.title || gettext("Source")}
      >
        <:action>
          <div class="flex gap-1">
            <button
              phx-click="edit_source"
              phx-value-id={source.id}
              class="btn btn-ghost btn-xs gap-1"
            >
              <.icon name="hero-pencil-square-micro" class="size-3.5" /> {gettext("Edit")}
            </button>
            <button
              phx-click="delete_source"
              phx-value-id={source.id}
              data-confirm={gettext("Delete this source?")}
              class="btn btn-ghost btn-xs text-error gap-1"
            >
              <.icon name="hero-trash-micro" class="size-3.5" /> {gettext("Delete")}
            </button>
          </div>
        </:action>
        <.field_list class="text-sm">
          <:item :if={source.author} label={gettext("Author")}>{source.author}</:item>
          <:item :if={source.editor} label={gettext("Editor")}>
            {source.editor}
            <span :if={source.editor_role} class="text-xs text-base-content/70">
              ({PlayLabels.editor_role_label(source.editor_role)})
            </span>
          </:item>
          <:item :if={source.canon60_editor} label={gettext("CANON 60 editor")}>
            {source.canon60_editor}
          </:item>
          <:item :if={source.publisher} label={gettext("Publisher")}>{source.publisher}</:item>
          <:item :if={source.pub_place} label={gettext("Place")}>{source.pub_place}</:item>
          <:item :if={source.pub_date} label={gettext("Date")}>{source.pub_date}</:item>
          <:item :if={source.language} label={gettext("Language")}>
            {PlayLabels.source_language_label(source.language)}
          </:item>
          <:item :if={source.note} label={gettext("Reference")}>
            <PlayText.inline_content text={source.note} />
          </:item>
          <:item :if={source.distributor} label={gettext("Provenance")}>
            {source.distributor}
          </:item>
        </.field_list>
      </.card>
    </.page>
    """
  end
end
