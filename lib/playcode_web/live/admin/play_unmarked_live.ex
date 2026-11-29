defmodule PlaycodeWeb.Admin.PlayUnmarkedLive do
  @moduledoc """
  /admin/plays/:id/unmarked: a play's .docx typed with no tags, read by the rules
  (`UnmarkedText`), shown whole with the pieces they doubt marked. A click opens any piece
  to correct it; the result goes to the premarked page as premarked text, through the
  browser's storage, and is imported from there. Only while the play is a draft.

  The page renders the pieces itself, one row each, so a click, a doubt and the editor stay
  tied to a piece; the stored form, with its warnings, is the premarked page's. The review
  lives in the browser (the `.UnmarkedReview` hook) until it is handed over.
  """

  use PlaycodeWeb, :live_view

  import PlaycodeWeb.Components.PlayText, only: [inline_content: 1]

  alias Phoenix.LiveView.JS
  alias Playcode.{ActivityLog, Catalogue}
  alias Playcode.Import.{UnmarkedText, WordLayout}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    play = Catalogue.get_play!(id)

    if play.is_complete do
      {:ok,
       socket
       |> put_flash(:error, gettext("A complete play's text is not replaced from Word."))
       |> push_navigate(to: ~p"/admin/plays/#{play.id}")}
    else
      {:ok,
       socket
       |> assign(:page_title, "#{play.title} — #{gettext("Unmarked text")}")
       |> assign(:play, play)
       |> assign(:play_context, %{play: play, active_tab: :unmarked})
       |> assign(paragraphs: nil, open: nil)
       |> assign_pieces([])
       |> allow_upload(:docx,
         accept: ~w(.docx),
         max_entries: 1,
         max_file_size: 10_000_000,
         auto_upload: true,
         progress: &read_docx/3
       )}
    end
  end

  defp read_docx(:docx, entry, socket) do
    if entry.done? do
      result =
        consume_uploaded_entry(socket, entry, fn %{path: path} ->
          {:ok, WordLayout.paragraphs(path)}
        end)

      case result do
        {:ok, paragraphs} ->
          {:noreply,
           socket
           |> assign(paragraphs: paragraphs, open: nil)
           |> assign_pieces(UnmarkedText.propose(paragraphs))
           |> push_event("unmarked:keep", %{paragraphs: paragraphs, corrections: []})}

        _not_read ->
          {:noreply, put_flash(socket, :error, gettext("Only .docx files are accepted."))}
      end
    else
      {:noreply, socket}
    end
  end

  defp assign_pieces(socket, pieces) do
    crowded =
      for {line, count} <- Enum.frequencies_by(pieces, & &1.line),
          count > 1,
          into: MapSet.new(),
          do: line

    assign(socket,
      pieces: pieces,
      crowded: crowded,
      doubts: Enum.count(pieces, &UnmarkedText.doubt?/1)
    )
  end

  @impl true
  def handle_event("validate_upload", _params, socket), do: {:noreply, socket}

  def handle_event("restore", %{"paragraphs" => paragraphs, "corrections" => corrections}, socket) do
    case UnmarkedText.restore(paragraphs, corrections) do
      {:ok, paragraphs, pieces} ->
        {:noreply, socket |> assign(paragraphs: paragraphs, open: nil) |> assign_pieces(pieces)}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("restore", _params, socket), do: {:noreply, socket}

  def handle_event("open", %{"id" => id}, socket) do
    case piece_id(socket, id) do
      nil -> {:noreply, socket}
      id -> {:noreply, assign(socket, :open, id)}
    end
  end

  def handle_event("close", _params, socket), do: {:noreply, assign(socket, :open, nil)}

  def handle_event("next", _params, socket),
    do: {:noreply, assign(socket, :open, next_doubt(socket.assigns.pieces, socket.assigns.open))}

  def handle_event("choose", %{"kind" => kind}, socket) do
    case Enum.find(UnmarkedText.kinds(), &(Atom.to_string(&1) == kind)) do
      nil -> {:noreply, socket}
      kind -> {:noreply, settle(socket, kind: kind)}
    end
  end

  def handle_event("fine", _params, socket), do: {:noreply, settle(socket, [])}

  def handle_event("aside", _params, %{assigns: %{open: id}} = socket) when id != nil do
    piece = Enum.at(socket.assigns.pieces, id)
    {:noreply, review(socket, id, aside: not piece.aside)}
  end

  def handle_event("aside", _params, socket), do: {:noreply, socket}

  def handle_event("hand_over", _params, socket) do
    text = UnmarkedText.premarked(socket.assigns.pieces)
    {:noreply, push_event(socket, "unmarked:hand_over", %{text: text})}
  end

  def handle_event("handed_over", _params, %{assigns: %{pieces: [_ | _]}} = socket) do
    play = socket.assigns.play

    ActivityLog.log!(%{
      user_id: socket.assigns.current_user.id,
      play_id: play.id,
      action: "review",
      resource_type: "play",
      resource_id: play.id,
      metadata: Map.put(UnmarkedText.summary(socket.assigns.pieces), :format, "unmarked text")
    })

    {:noreply, push_navigate(socket, to: ~p"/admin/plays/#{play.id}/premarked")}
  end

  def handle_event("handed_over", _params, socket), do: {:noreply, socket}

  def handle_event("hand_over_failed", _params, socket) do
    {:noreply,
     put_flash(
       socket,
       :error,
       gettext("This browser could not keep the text: the review stays here.")
     )}
  end

  defp piece_id(socket, id) when is_binary(id) do
    case Integer.parse(id) do
      {id, ""} -> piece_id(socket, id)
      _ -> nil
    end
  end

  defp piece_id(socket, id)
       when is_integer(id) and id >= 0 and id < length(socket.assigns.pieces),
       do: id

  defp piece_id(_socket, _id), do: nil

  defp next_doubt(pieces, from) do
    from = from || -1

    found =
      Enum.find(pieces, &(&1.id > from and UnmarkedText.doubt?(&1))) ||
        Enum.find(pieces, &UnmarkedText.doubt?/1)

    found && found.id
  end

  defp settle(%{assigns: %{open: nil}} = socket, _changes), do: socket

  defp settle(%{assigns: %{open: id}} = socket, changes) do
    doubted? = socket.assigns.pieces |> Enum.at(id) |> UnmarkedText.doubt?()
    socket = review(socket, id, changes)
    assign(socket, :open, if(doubted?, do: next_doubt(socket.assigns.pieces, id)))
  end

  defp review(socket, id, changes) do
    pieces = UnmarkedText.review(socket.assigns.pieces, id, changes)

    socket
    |> assign_pieces(pieces)
    |> push_event("unmarked:keep", %{corrections: UnmarkedText.kept(pieces)})
  end

  defp kind_label(:speaker), do: gettext("speaker")
  defp kind_label(:v), do: gettext("verse")
  defp kind_label(:vi), do: gettext("initial part")
  defp kind_label(:vm), do: gettext("middle part")
  defp kind_label(:vf), do: gettext("final part")
  defp kind_label(:pr), do: gettext("prose")
  defp kind_label(:stage), do: gettext("stage direction")
  defp kind_label(:mark), do: gettext("aside's mark")
  defp kind_label(:scene), do: gettext("scene")
  defp kind_label(:act), do: gettext("act")

  defp tag(kind), do: "{#{UnmarkedText.tag(kind)}}"

  defp message(:stage_after_heading), do: gettext("a stage direction after the heading")

  defp message(:after_heading),
    do: gettext("after the heading, on its line: a stage direction?")

  defp message(:act_heading), do: gettext("an act's heading")
  defp message(:scene_heading), do: gettext("a scene's heading")
  defp message(:all_italic), do: gettext("the whole paragraph is in italics")

  defp message(:bracketed_entrance),
    do: gettext("opens in brackets or parentheses with an entrance or an exit")

  defp message(:english_entrance),
    do: gettext("a line of its own opening with Enter, Exit or Exeunt")

  defp message(:entrance_verb), do: gettext("opens with a verb of entrance or exit")
  defp message(:whole_line_brackets), do: gettext("the whole line is in brackets")

  defp message(:whole_line_parentheses),
    do: gettext("the whole line is in parentheses: a stage direction or an aside?")

  defp message(:recurring_name), do: gettext("a name the text repeats at the start of its lines")

  defp message(:capitals_set_apart),
    do: gettext("in capitals and set apart, but the text does not repeat it")

  defp message(:set_apart_like_names),
    do: gettext("set apart as the text's names are, but it does not repeat")

  defp message(:capitals_name), do: gettext("a name in capitals at the start of the line")
  defp message(:italic_bracketed), do: gettext("italics in parentheses or brackets")

  defp message(:italic_at_end),
    do: gettext("italics at the end of the line, without parentheses: a stage direction?")

  defp message(:exit_after_tab), do: gettext("an exit after a tab, at the end of the line")

  defp message(:exit_after_stop),
    do: gettext("an exit after the end of a sentence, at the end of the line")

  defp message(:after_tab),
    do: gettext("after a tab, at the end of the line: a stage direction?")

  defp message(:in_brackets), do: gettext("in brackets")
  defp message(:opens_aside), do: gettext("opens an aside")

  defp message({:aside_to_dash, mark}),
    do: gettext("after “%{mark}”; where the aside ends is a guess: at the dash", mark: mark)

  defp message({:aside_to_end, mark}),
    do:
      gettext("after “%{mark}”; where the aside ends is a guess: at the end of the speech",
        mark: mark
      )

  defp message(:lower_parenthesis),
    do: gettext("a parenthesis in lower case at the start: a stage direction?")

  defp message(:roman_parenthesis), do: gettext("in parentheses and not in italics: an aside?")

  defp message(:open_parenthesis),
    do: gettext("a parenthesis opened and not closed on the line: an aside?")

  defp message(:stage_continues),
    do: gettext("goes on with the stage direction of the line before")

  defp message(:name_with_text),
    do:
      gettext(
        "a name followed by text on its line, where names stand on lines of their own: a stage direction?"
      )

  defp message(:centred_plain),
    do: gettext("centred, with no name and no italics: a stage direction?")

  defp message(:no_name_no_indent), do: gettext("no name and no indent: a stage direction?")

  defp message(:aside_runs_on),
    do: gettext("goes on with the aside opened above: how far does it run?")

  defp message({:pushed_overlong, count}),
    do:
      gettext(
        "starts to the right (%{count} spaces more), but with the verse before it is far over the measure: a whole verse?",
        count: count
      )

  defp message({:pushed, count}),
    do:
      gettext("starts to the right (%{count} spaces more): it continues the verse before",
        count: count
      )

  defp message({:pushed_a_little, count}),
    do:
      gettext(
        "starts a little to the right (%{count} spaces), but with the verse before it is over the measure: a whole verse?",
        count: count
      )

  defp message(:fits_measure),
    do: gettext("with the verse before it makes the measure of one verse: does it continue it?")

  defp message(:prose_indent), do: gettext("but the paragraph has prose's indent")
  defp message(:long_paragraph), do: gettext("a long paragraph, of more than one line")

  defp message(:indented_line),
    do: gettext("a line indented with spaces: the speech goes on in verse")

  defp message(:run_indented),
    do: gettext("a short line, and the speech goes on in indented lines")

  defp message({:short_run, count}),
    do: gettext("%{count} short lines running in the speech", count: count)

  defp message(:lower_case_line),
    do: gettext("a line opens in lower case: a prose paragraph broken into lines")

  defp message(:wrapped_prose),
    do: gettext("lines that open in lower case or break mid-sentence: prose broken into lines")

  defp message(:long_lines_paused),
    do: gettext("long lines, each ending at a pause: prose or long verses?")

  defp message(:nothing_to_continue), do: gettext("but there is no verse before to continue")

  defp message(:next_starts_right),
    do: gettext("the next speech starts to the right: the verse goes on there")

  defp message(:next_may_continue), do: gettext("the next speech may continue this verse")
  defp message(:continued_in_turn), do: gettext("and the next speech continues it in turn")

  defp message({:between, :v}),
    do: gettext("a short line; the speeches before and after are in verse")

  defp message({:between, :pr}),
    do: gettext("a short line; the speeches before and after are in prose")

  defp message(:between_verse_and_prose), do: gettext("a short line, between verse and prose")
  defp message({:nearest, :v}), do: gettext("a short line; the nearest speech is in verse")
  defp message({:nearest, :pr}), do: gettext("a short line; the nearest speech is in prose")

  defp message(:nothing_around),
    do: gettext("a short line, with nothing around to decide between verse and prose")

  attr :piece, :map, required: true
  attr :open, :integer, default: nil
  attr :crowded, :boolean, required: true

  defp piece(assigns) do
    assigns = assign(assigns, :doubt, UnmarkedText.doubt?(assigns.piece))

    ~H"""
    <button
      type="button"
      id={"piece-#{@piece.id}"}
      phx-click="open"
      phx-value-id={@piece.id}
      aria-expanded={to_string(@open == @piece.id)}
      class={[
        "block w-full cursor-pointer rounded-sm border-l-4 py-px pl-2 text-left",
        cond do
          @doubt -> "border-warning bg-warning/10"
          @piece.reviewed -> "border-success in-[.dim-calm]:opacity-40"
          true -> "border-transparent in-[.dim-calm]:opacity-40"
        end,
        @open == @piece.id && "outline-2 outline-primary",
        piece_class(@piece.kind, @crowded)
      ]}
    >
      <span :if={@doubt} class="sr-only">{gettext("Doubt:")}</span>
      <span class={[@piece.aside && "italic"]}><.inline_content text={@piece.text} /></span>
      <span :if={@piece.aside} class="badge badge-sm badge-outline ml-1 not-italic">
        {gettext("aside")}
      </span>
      <span
        :if={@piece.kind in [:vi, :vm, :vf]}
        class="badge badge-sm badge-outline badge-info ml-1"
      >
        {part_letter(@piece.kind)}
      </span>
    </button>
    """
  end

  defp piece_class(:act, _crowded), do: "mt-4 text-center font-sans font-semibold tracking-wider"
  defp piece_class(:scene, _crowded), do: "mt-3 text-center font-sans text-base-content/80"

  defp piece_class(:speaker, _crowded),
    do: "mt-2 pl-10 font-sans text-xs font-semibold tracking-wider text-primary"

  defp piece_class(:stage, false), do: "my-1 text-center italic text-base-content/80"
  defp piece_class(kind, _crowded) when kind in [:stage, :mark], do: "pl-8 italic"
  defp piece_class(kind, _crowded) when kind in [:vm, :vf], do: "pl-24"
  defp piece_class(_kind, _crowded), do: "pl-8"

  defp part_letter(:vi), do: "I"
  defp part_letter(:vm), do: "M"
  defp part_letter(:vf), do: "F"

  attr :piece, :map, required: true
  attr :runs, :list, required: true

  defp editor(assigns) do
    ~H"""
    <div
      id="unmarked-editor"
      class="my-2 ml-3 grid cursor-default gap-2 rounded-box border-2 border-primary bg-base-100 p-3 font-sans text-sm"
    >
      <div class="grid gap-1">
        <span class="text-xs uppercase tracking-wide text-base-content/70">
          {gettext("As typed · line %{number}", number: @piece.line + 1)}
        </span>
        <code
          class="whitespace-pre-wrap rounded bg-base-200 px-2 py-1 font-mono text-xs"
          phx-no-format
        ><%= for {tab?, part, italic?} <- typed_parts(@runs) do %><span :if={tab?} class="text-info">→</span><i :if={italic?}>{part}</i><span :if={not italic?}>{part}</span><% end %></code>
      </div>
      <p>
        {gettext("Playcode proposes")}
        <strong>
          {kind_label(@piece.proposed_kind)}{if @piece.proposed_aside, do: " · #{gettext("aside")}"}
        </strong>: {Enum.map_join(
          @piece.reasons,
          "; ",
          &message/1
        )}
        <span :if={not @piece.sure} class="font-semibold">{gettext("(the rules doubt it)")}</span>
      </p>
      <div class="flex flex-wrap gap-1" role="group" aria-label={gettext("Kind")}>
        <button
          :for={{kind, key} <- Enum.zip(UnmarkedText.kinds(), ~w(1 2 3 4 5 6 7 8 9 0))}
          type="button"
          data-kind={kind}
          phx-click="choose"
          phx-value-kind={kind}
          aria-pressed={to_string(@piece.kind == kind)}
          class={[
            "btn btn-xs gap-1",
            if(@piece.kind == kind, do: "btn-primary", else: "btn-ghost border-base-300")
          ]}
        >
          <kbd class="kbd kbd-xs text-base-content">{key}</kbd>
          {kind_label(kind)}
          <span class="font-mono">{tag(kind)}</span>
        </button>
      </div>
      <div class="flex flex-wrap items-center gap-3">
        <button id="unmarked-fine" type="button" phx-click="fine" class="btn btn-primary btn-xs">
          {gettext("It is fine")} <kbd class="kbd kbd-xs text-base-content">↵</kbd>
        </button>
        <label :if={UnmarkedText.spoken?(@piece.kind)} class="flex items-center gap-1">
          <input
            id="unmarked-aside"
            type="checkbox"
            class="checkbox checkbox-xs"
            checked={@piece.aside}
            phx-click="aside"
          />
          {gettext("said aside")} <span class="font-mono">((…))</span>
        </label>
        <button id="unmarked-close" type="button" phx-click="close" class="btn btn-ghost btn-xs">
          {gettext("Close")} <kbd class="kbd kbd-xs text-base-content">Esc</kbd>
        </button>
      </div>
    </div>
    """
  end

  defp typed_parts(runs) do
    for run <- runs, {part, i} <- Enum.with_index(String.split(run.text, "\t")) do
      {i > 0, part, run.italic}
    end
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :front, Enum.filter(assigns.pieces, & &1.front_matter))

    ~H"""
    <.page>
      <.page_header>
        {gettext("Unmarked text")}
        <:subtitle>
          {gettext(
            "Drop the play's .docx as it was typed, with no tags: Playcode proposes what each piece is. Nothing is stored until you import from the premarked page."
          )}
        </:subtitle>
        <:actions>
          <.link navigate={~p"/admin/plays/#{@play.id}/premarked"} class="btn btn-ghost btn-sm">
            {gettext("Premarked text")}
          </.link>
        </:actions>
      </.page_header>

      <div
        id="unmarked"
        phx-hook=".UnmarkedReview"
        data-play={@play.id}
        data-open={@open}
      >
        <section
          class="card mb-4 border border-base-300 bg-base-100 p-3"
          aria-label={gettext("The .docx")}
          phx-drop-target={@uploads.docx.ref}
        >
          <form id="unmarked-upload" phx-change="validate_upload">
            <label class="btn btn-sm btn-ghost border-base-300 has-[:focus-visible]:outline has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-primary">
              <.icon name="hero-arrow-up-tray" class="size-4" />
              {gettext("Drop or choose the .docx")}
              <.live_file_input upload={@uploads.docx} class="sr-only" />
            </label>
            <p
              :for={
                error <-
                  upload_errors(@uploads.docx) ++
                    Enum.flat_map(@uploads.docx.entries, &upload_errors(@uploads.docx, &1))
              }
              role="alert"
              class="text-error text-xs"
            >
              {upload_error(error)}
            </p>
          </form>
        </section>

        <section
          :if={@paragraphs}
          id="unmarked-summary"
          aria-label={gettext("Summary")}
          class="card mb-4 grid gap-2 border border-base-300 bg-base-100 p-3 text-sm"
        >
          <p class="flex flex-wrap gap-x-4">
            <span class="font-semibold">
              {ngettext("1 piece", "%{count} pieces", length(@pieces))}
            </span>
            <span class="badge badge-warning badge-sm font-semibold">
              {ngettext("1 doubt", "%{count} doubts", @doubts)}
            </span>
            <span>
              {ngettext("1 reviewed", "%{count} reviewed", Enum.count(@pieces, & &1.reviewed))}
            </span>
          </p>
          <p class="border-l-4 border-info pl-2">
            {gettext(
              "Only the rules have read this text: what carries no doubt is not checked, so read the play through."
            )}
          </p>
        </section>

        <section
          :if={@paragraphs}
          class="card border border-base-300 bg-base-100 p-3"
          aria-labelledby="unmarked-play-label"
        >
          <div class="mb-2 flex flex-wrap items-center gap-x-4 gap-y-2 text-sm">
            <h2 id="unmarked-play-label" class="font-semibold">
              {gettext("The play as it would be stored")}
            </h2>
            <button
              id="unmarked-next"
              type="button"
              phx-click="next"
              class="btn btn-xs"
              disabled={@doubts == 0}
            >
              {gettext("Next doubt (%{count})", count: @doubts)}
              <kbd class="kbd kbd-xs text-base-content">N</kbd>
            </button>
            <label class="flex items-center gap-1">
              <input
                type="checkbox"
                class="checkbox checkbox-xs"
                phx-click={JS.toggle_class("dim-calm", to: "#unmarked-play")}
              />
              {gettext("Dim what carries no doubt")}
            </label>
            <span class="text-base-content/70">{gettext("A click on any piece opens it.")}</span>
          </div>
          <div
            id="unmarked-play"
            tabindex="0"
            role="region"
            aria-labelledby="unmarked-play-label"
            class="h-[75vh] min-h-96 overflow-y-auto rounded border border-base-300 bg-base-200 py-2 pr-3 pl-2 font-serif"
          >
            <section
              :if={@front != []}
              id="unmarked-front-matter"
              aria-labelledby="unmarked-front-matter-label"
              class="mb-3 text-base-content/70"
            >
              <h3
                id="unmarked-front-matter-label"
                class="font-sans text-xs uppercase tracking-wide"
              >
                {gettext("Front matter")}
              </h3>
              <div :for={piece <- @front} :key={piece.id}>
                <.piece piece={piece} open={@open} crowded={false} />
                <.editor
                  :if={piece.id == @open}
                  piece={piece}
                  runs={Enum.at(@paragraphs, piece.line).runs}
                />
              </div>
            </section>
            <div :for={piece <- @pieces} :if={not piece.front_matter} :key={piece.id}>
              <.piece piece={piece} open={@open} crowded={MapSet.member?(@crowded, piece.line)} />
              <.editor
                :if={piece.id == @open}
                piece={piece}
                runs={Enum.at(@paragraphs, piece.line).runs}
              />
            </div>
          </div>
        </section>

        <div :if={@paragraphs} class="mt-4 flex flex-wrap items-center gap-4">
          <button
            id="unmarked-hand-over"
            type="button"
            phx-click="hand_over"
            class="btn btn-primary"
          >
            {gettext("To the premarked text")}
          </button>
          <p class="max-w-prose text-sm text-base-content/80">
            {gettext(
              "The text goes, with its tags, to the premarked page, which shows it as it would be stored and imports it."
            )}
          </p>
        </div>
      </div>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".UnmarkedReview">
        export default {
          mounted() {
            this.key = `playcode.unmarked.${this.el.dataset.play}`
            this.kept = this.stored(() => JSON.parse(localStorage.getItem(this.key)))
            if (this.kept) this.pushEvent("restore", this.kept)
            this.handleEvent("unmarked:keep", (kept) => {
              this.kept = {...this.kept, ...kept}
              this.stored(() => localStorage.setItem(this.key, JSON.stringify(this.kept)))
            })
            this.handleEvent("unmarked:hand_over", ({text}) => {
              const done = this.stored(() => {
                localStorage.setItem(`playcode.premarked.${this.el.dataset.play}`, text)
                localStorage.removeItem(this.key)
                return true
              })
              this.pushEvent(done ? "handed_over" : "hand_over_failed", {})
            })
            this.onKey = (event) => this.keydown(event)
            document.addEventListener("keydown", this.onKey)
          },
          updated() {
            if (this.el.dataset.open && this.el.dataset.open !== this.shown) {
              document.getElementById("unmarked-editor")?.scrollIntoView({block: "nearest"})
            }
            this.shown = this.el.dataset.open
          },
          destroyed() { document.removeEventListener("keydown", this.onKey) },
          stored(use) { try { return use() } catch (_error) { return null } },
          keydown(event) {
            if (event.ctrlKey || event.metaKey || event.altKey) return
            if (event.target.closest("input, textarea, select")) return
            const click = (selector) => document.querySelector(selector)?.click()
            const open = this.el.dataset.open
            const key = event.key.toLowerCase()
            if (key === "n") click("#unmarked-next")
            else if (open && key === "escape") click("#unmarked-close")
            else if (open && key === "enter") click("#unmarked-fine")
            else if (open && /^[0-9]$/.test(key)) {
              document.querySelectorAll("#unmarked-editor [data-kind]")[(Number(key) + 9) % 10]?.click()
            } else return
            event.preventDefault()
          }
        }
      </script>
    </.page>
    """
  end

  defp upload_error(:not_accepted), do: gettext("Only .docx files are accepted.")
  defp upload_error(:too_large), do: gettext("The file is over 10 MB.")
  defp upload_error(:too_many_files), do: gettext("One file at a time.")
  defp upload_error(error), do: inspect(error)
end
