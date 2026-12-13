defmodule PlaycodeWeb.AdminComponents do
  @moduledoc """
  The admin's parts, drawn after the mockup the owner approved on 2026-11-12
  (`docs/superpowers/specs/2026-11-12-admin-design-mock.html`): a page at one of two widths
  and its heading, a card, a label and value list, a count tile, a play's state band, a
  zone to drop files on, and an empty tab's notice.
  The download group is in `PlaycodeWeb.CoreComponents`.
  """
  use Phoenix.Component
  use Gettext, backend: PlaycodeWeb.Gettext

  import PlaycodeWeb.CoreComponents, only: [icon: 1]

  alias Playcode.Export.SiteStatus

  @doc """
  An admin page: `:list` for lists and overviews, `:form` for a form, so the content keeps
  its width from one tab to the next.
  """
  attr :width, :atom, values: [:list, :form], default: :list
  slot :inner_block, required: true

  def page(assigns) do
    ~H"""
    <div class={["mx-auto px-4 py-8", if(@width == :form, do: "max-w-4xl", else: "max-w-7xl")]}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc "A page's heading: the `h1`, what the page is for, and its actions."
  slot :inner_block, required: true
  slot :subtitle
  slot :actions

  def page_header(assigns) do
    ~H"""
    <header class="mb-6 flex flex-wrap items-start justify-between gap-4">
      <div class="min-w-0">
        <h1 class="font-serif text-3xl font-semibold leading-tight text-base-content">
          {render_slot(@inner_block)}
        </h1>
        <p :if={@subtitle != []} class="mt-1 max-w-2xl text-sm text-base-content/70">
          {render_slot(@subtitle)}
        </p>
      </div>
      <div :if={@actions != []} class="flex flex-wrap items-center gap-2">
        {render_slot(@actions)}
      </div>
    </header>
    """
  end

  @doc """
  A card: a titled section with an optional action at the right of its title. `dashed`
  marks one whose action replaces something.
  """
  attr :title, :string, required: true
  attr :count, :integer, default: nil
  attr :id, :string, default: nil
  attr :dashed, :boolean, default: false
  attr :class, :string, default: nil
  slot :action
  slot :inner_block, required: true

  def card(assigns) do
    ~H"""
    <section
      id={@id}
      class={[
        "mb-5 rounded-box border border-base-300 bg-base-100 px-4 py-4",
        @dashed && "border-dashed",
        @class
      ]}
    >
      <header class="mb-2.5 flex items-baseline justify-between gap-4">
        <h2 class="text-base font-semibold text-base-content">
          {@title}
          <span :if={@count} class="ml-1 font-normal tabular-nums text-base-content/70">
            {@count}
          </span>
        </h2>
        <div :if={@action != []} class="text-sm">{render_slot(@action)}</div>
      </header>
      {render_slot(@inner_block)}
    </section>
    """
  end

  @doc "Labels and values, aligned in two columns. An item left out with `:if` leaves no row."
  attr :class, :string, default: nil

  slot :item, required: true do
    attr :label, :string, required: true
  end

  def field_list(assigns) do
    ~H"""
    <dl class={["grid grid-cols-[minmax(0,9.5rem)_minmax(0,1fr)] gap-x-4 gap-y-1.5", @class]}>
      <%= for item <- @item do %>
        <dt class="pt-0.5 text-sm text-base-content/70">{item.label}</dt>
        <dd class="min-w-0 break-words">{render_slot(item)}</dd>
      <% end %>
    </dl>
    """
  end

  @doc """
  A count that links to its section; none reads as an invitation to add one, unless `add`
  says otherwise. A nil count shows a dash.
  """
  attr :id, :string, default: nil
  attr :count, :integer, required: true
  attr :label, :string, required: true
  attr :detail, :string, default: nil
  attr :add, :boolean, default: nil
  attr :navigate, :string, required: true

  def count_tile(assigns) do
    assigns = update(assigns, :add, &if(is_nil(&1), do: assigns.count == 0, else: &1))

    ~H"""
    <.link
      id={@id}
      navigate={@navigate}
      class="block rounded-box border border-base-300 bg-base-100 px-3.5 py-2.5 hover:border-primary"
    >
      <span class={[
        "block text-2xl font-semibold tabular-nums",
        @count in [0, nil] && "text-base-content/70"
      ]}>
        {@count || "—"}
      </span>
      <span class="text-sm text-base-content/70">
        {@label}<span :if={@add} class="font-semibold text-primary"> · {gettext("add")}</span>
      </span>
      <span :if={@detail} class="block text-xs text-base-content/70">{@detail}</span>
    </.link>
    """
  end

  @doc """
  Who sees the play, here and on the published site, with the one button that changes it.
  It sends `set_status` with the status the button gives. `live` is the live site's
  `content_version` by code (`SiteStatus.live/1`), the play's own entry being enough.
  """
  attr :play, :map, required: true
  attr :live, :map, default: %{}

  def state_band(assigns) do
    assigns = assign(assigns, :site_state, SiteStatus.state(assigns.play, assigns.live))

    ~H"""
    <div
      id="play-state"
      class={[
        "my-5 flex flex-wrap items-center justify-between gap-3 rounded-box border px-4 py-3",
        if(@play.is_complete,
          do: "border-success/40 bg-success/10",
          else: "border-warning/40 bg-warning/10"
        )
      ]}
    >
      <p>
        <span class={[
          "badge badge-sm mr-2 font-semibold",
          if(@play.is_complete, do: "badge-success", else: "badge-warning")
        ]}>
          {if @play.is_complete, do: gettext("Complete"), else: gettext("Draft")}
        </span>
        <.site_badge state={@site_state} class="mr-2" />
        {state_sentence(@site_state)}
      </p>
      <button
        :if={!@play.is_complete}
        phx-click="set_status"
        phx-value-status="complete"
        class="btn btn-sm btn-outline btn-primary"
      >
        {gettext("Mark as complete")}
      </button>
      <button
        :if={@play.is_complete}
        phx-click="set_status"
        phx-value-status="draft"
        class="btn btn-sm btn-outline btn-primary"
      >
        {gettext("Back to draft")}
      </button>
    </div>
    """
  end

  defp state_sentence(:draft), do: gettext("Only the team sees it.")
  defp state_sentence(:waiting), do: gettext("It goes on the site with the next Publish.")

  defp state_sentence(:changed),
    do: gettext("On the site; your changes go online with the next Publish.")

  defp state_sentence(:leaving), do: gettext("The next Publish takes it off the site.")
  defp state_sentence(:live), do: gettext("On the site as it is.")

  @doc "Where a play stands on the live site (`SiteStatus.state/2`), as a badge."
  attr :state, :atom, required: true
  attr :class, :string, default: nil

  def site_badge(assigns) do
    ~H"""
    <span class={["badge badge-sm whitespace-nowrap", site_badge_class(@state), @class]}>
      {site_label(@state)}
    </span>
    """
  end

  @doc "What a play's state on the live site (`SiteStatus.state/2`) reads as."
  def site_label(:draft), do: gettext("Not published")
  def site_label(:waiting), do: gettext("Waiting to be published")
  def site_label(:changed), do: gettext("Unpublished changes")
  def site_label(:leaving), do: gettext("Leaving the site")
  def site_label(:live), do: gettext("On the site")

  defp site_badge_class(:draft), do: "badge-ghost"
  defp site_badge_class(:waiting), do: "badge-info"
  defp site_badge_class(:changed), do: "badge-warning"
  defp site_badge_class(:leaving), do: "badge-neutral"
  defp site_badge_class(:live), do: "badge-success"

  @doc """
  A file upload as a zone to drop files on or click, named in the page's language rather
  than by the browser's own button. The input inside it is what the keyboard reaches.
  """
  attr :upload, Phoenix.LiveView.UploadConfig, required: true
  attr :label, :string, required: true
  attr :hint, :string, default: nil
  attr :disabled, :boolean, default: false

  def drop_zone(assigns) do
    ~H"""
    <label
      phx-drop-target={@upload.ref}
      class={[
        "flex flex-col items-center gap-1 rounded-box border-2 border-dashed border-base-300 bg-base-100 px-4 py-6 text-center",
        "has-[:focus-visible]:outline has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-primary",
        if(@disabled, do: "opacity-60", else: "cursor-pointer hover:border-primary")
      ]}
    >
      <.icon name="hero-arrow-up-tray" class="size-6 text-primary" />
      <span class="font-medium">{@label}</span>
      <span :if={@hint} class="text-sm text-base-content/70">{@hint}</span>
      <.live_file_input upload={@upload} class="sr-only" disabled={@disabled} />
    </label>
    """
  end

  @doc "What an empty tab lacks, with the one way to add it."
  attr :icon, :string, required: true
  slot :inner_block, required: true
  slot :action

  def empty_state(assigns) do
    ~H"""
    <div
      id="empty-state"
      class="mb-5 rounded-box border border-dashed border-base-300 bg-base-100 py-12 text-center text-base-content/70"
    >
      <.icon name={@icon} class="mx-auto mb-3 size-10 opacity-40" />
      <p class="text-sm">{render_slot(@inner_block)}</p>
      <div :if={@action != []} class="mt-3">{render_slot(@action)}</div>
    </div>
    """
  end
end
