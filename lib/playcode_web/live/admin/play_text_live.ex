defmodule PlaycodeWeb.Admin.PlayTextLive do
  @moduledoc """
  /admin/plays/:id/text, Text from Word: a play's .docx, premarked or typed with no tags,
  or its pasted text, read into pieces (`TextFromWord`), each on a row of its own. The
  rules' doubts and the import's warnings (`PieceDraft`) mark their rows; a click opens any
  piece to correct it, and the import replaces the play's text with the premarked text the
  pieces come to. Only while the play is a draft.

  The review lives in the browser (`assets/js/text_review.mjs`) until it is imported.
  """

  use PlaycodeWeb, :live_view

  alias Playcode.{ActivityLog, Catalogue, PlayContent}

  alias Playcode.Import.{
    KeptReview,
    OriginalRows,
    Piece,
    PieceDraft,
    TextFromWord,
    WordLayout,
    WordParser
  }

  require Piece
  alias Playcode.PlayContent.InlineMarkup
  alias PlaycodeWeb.Admin.PlayTextRow

  import PlaycodeWeb.Components.PlayText, only: [inline_content: 1]

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    play = Catalogue.get_play_with_all!(id)

    if play.is_complete do
      {:ok,
       socket
       |> put_flash(:error, complete_message())
       |> push_navigate(to: ~p"/admin/plays/#{play.id}")}
    else
      {:ok,
       socket
       |> assign(:page_title, "#{play.title} — #{gettext("Text from Word")}")
       |> assign(:play, play)
       |> assign(:play_context, %{play: play, active_tab: :text})
       |> assign(paragraphs: nil, format: :unmarked, tags: 0, open: nil, sent_open: nil)
       |> assign(too_long?: false, waiting: nil)
       |> assign(pane: :review, bookmarks: MapSet.new(), unfolded: MapSet.new(), fold?: true)
       |> assign(:original, original(play))
       |> assign_pieces([])
       |> sync_rows()
       |> allow_upload(:docx,
         accept: ~w(.docx),
         max_entries: 1,
         max_file_size: 10_000_000,
         auto_upload: true,
         progress: &read_docx/3
       )}
    end
  end

  defp complete_message, do: gettext("A complete play's text is not replaced from Word.")

  defp original(%{parent_play: %{} = original}),
    do: %{title: original.title, divisions: PlayContent.load_play_content(original.id)}

  defp original(_play), do: nil

  defp read_docx(:docx, entry, socket) do
    if entry.done? do
      result =
        consume_uploaded_entry(socket, entry, fn %{path: path} ->
          {:ok, WordLayout.paragraphs(path)}
        end)

      case result do
        {:ok, paragraphs} ->
          {:noreply, socket |> offer(paragraphs, entry.client_name) |> sync_rows()}

        {:error, :too_large} ->
          {:noreply,
           put_flash(socket, :error, gettext("The text in this .docx is too large to read."))}

        _not_read ->
          {:noreply, put_flash(socket, :error, gettext("Only .docx files are accepted."))}
      end
    else
      {:noreply, socket}
    end
  end

  defp offer(socket, paragraphs, name) do
    if reviewed(socket.assigns.pieces) > 0 or MapSet.size(socket.assigns.bookmarks) > 0,
      do: assign(socket, :waiting, %{name: name, paragraphs: paragraphs}),
      else: read(socket, paragraphs)
  end

  defp reviewed(pieces), do: Enum.count(pieces, & &1.reviewed)

  defp read(socket, paragraphs) do
    {format, tags} = TextFromWord.format(paragraphs)

    socket
    |> assign(paragraphs: paragraphs, format: format, tags: tags, open: nil, too_long?: false)
    |> assign(:waiting, nil)
    |> assign(bookmarks: MapSet.new(), unfolded: MapSet.new())
    |> assign_pieces(TextFromWord.read(format, paragraphs, socket.assigns.play.language))
    |> push_event("text:keep", %{
      format: format,
      paragraphs: paragraphs,
      corrections: [],
      bookmarks: []
    })
  end

  defp assign_pieces(socket, pieces) do
    crowded =
      for {line, count} <- Enum.frequencies_by(pieces, & &1.line),
          count > 1,
          into: MapSet.new(),
          do: line

    review = PieceDraft.build(pieces, socket.assigns.play)

    assign(socket,
      pieces: pieces,
      crowded: crowded,
      review: review,
      beside: beside(pieces, socket.assigns.original),
      doubts: Enum.count(pieces, &Piece.doubt?/1),
      warnings: Enum.count(pieces, &PieceDraft.to_correct?(review, &1)),
      to_look_at: Enum.count(pieces, &PieceDraft.to_look_at?(review, &1))
    )
  end

  @impl true
  def handle_event(event, params, socket) do
    {:noreply, socket} = event(event, params, socket)
    {:noreply, sync_rows(socket)}
  end

  defp event("validate_upload", _params, socket), do: {:noreply, socket}

  defp event("paste", %{"text" => text}, socket) when is_binary(text) do
    cond do
      byte_size(text) > TextFromWord.max_bytes() ->
        {:noreply, assign(socket, :too_long?, true)}

      String.trim(text) == "" ->
        {:noreply, socket}

      true ->
        {:noreply,
         offer(socket, WordLayout.paragraphs_from_text(text), gettext("The pasted text"))}
    end
  end

  defp event("paste", _params, socket), do: {:noreply, socket}

  defp event("replace", _params, %{assigns: %{waiting: %{paragraphs: paragraphs}}} = socket),
    do: {:noreply, read(socket, paragraphs)}

  defp event("replace", _params, socket), do: {:noreply, socket}
  defp event("keep", _params, socket), do: {:noreply, assign(socket, :waiting, nil)}

  defp event(
         "restore",
         %{"format" => format, "paragraphs" => paragraphs, "corrections" => corrections} =
           params,
         socket
       )
       when format in ["premarked", "unmarked"] do
    format = String.to_existing_atom(format)
    marks = for %{"id" => id, "text" => text} <- List.wrap(params["bookmarks"]), do: {id, text}

    case KeptReview.restore(format, paragraphs, corrections, socket.assigns.play.language) do
      {:ok, paragraphs, pieces} ->
        {_format, tags} = TextFromWord.format(paragraphs)

        {:noreply,
         socket
         |> assign(paragraphs: paragraphs, format: format, tags: tags, open: nil)
         |> assign(bookmarks: bookmarked(pieces, marks), unfolded: MapSet.new())
         |> assign_pieces(pieces)}

      :error ->
        {:noreply, socket}
    end
  end

  defp event("restore", _params, socket), do: {:noreply, socket}

  defp event("not_kept", _params, socket) do
    {:noreply,
     put_flash(
       socket,
       :error,
       gettext("The browser could not keep this review: reloading the page would lose it.")
     )}
  end

  defp event("read_as", %{"format" => format}, %{assigns: %{paragraphs: [_ | _]}} = socket)
       when format in ["premarked", "unmarked"] do
    format = String.to_existing_atom(format)
    %{paragraphs: paragraphs, pieces: pieces} = socket.assigns
    marks = for id <- socket.assigns.bookmarks, do: {id, Enum.at(pieces, id).text}

    pieces =
      KeptReview.read(
        format,
        paragraphs,
        KeptReview.corrections(pieces),
        socket.assigns.play.language
      )

    {:noreply,
     socket
     |> assign(format: format, open: nil, unfolded: MapSet.new())
     |> assign(:bookmarks, bookmarked(pieces, marks))
     |> assign_pieces(pieces)
     |> push_event("text:keep", %{format: format, corrections: KeptReview.corrections(pieces)})}
  end

  defp event("read_as", _params, socket), do: {:noreply, socket}

  defp event("open", %{"id" => id}, socket) do
    case piece_id(socket, id) do
      nil -> {:noreply, socket}
      id -> {:noreply, assign(socket, :open, id)}
    end
  end

  defp event("bookmark", %{"id" => id}, socket) do
    case piece_id(socket, id) do
      nil ->
        {:noreply, socket}

      id ->
        bookmarks = socket.assigns.bookmarks

        bookmarks =
          if id in bookmarks, do: MapSet.delete(bookmarks, id), else: MapSet.put(bookmarks, id)

        kept =
          for id <- Enum.sort(bookmarks),
              do: %{id: id, text: Enum.at(socket.assigns.pieces, id).text}

        {:noreply,
         socket |> assign(:bookmarks, bookmarks) |> push_event("text:keep", %{bookmarks: kept})}
    end
  end

  defp event("next_bookmark", _params, socket) do
    marks = Enum.sort(socket.assigns.bookmarks)
    from = socket.assigns.open || -1
    {:noreply, assign(socket, :open, Enum.find(marks, &(&1 > from)) || List.first(marks))}
  end

  defp event("unfold", %{"from" => from, "to" => to}, socket) do
    case {piece_id(socket, from), piece_id(socket, to)} do
      {from, to} when is_integer(from) and is_integer(to) and from <= to ->
        {:noreply, update(socket, :unfolded, &MapSet.union(&1, MapSet.new(from..to)))}

      _ ->
        {:noreply, socket}
    end
  end

  defp event("fold", _params, socket), do: {:noreply, update(socket, :fold?, &(not &1))}

  defp event("pane", %{"pane" => pane}, socket) when pane in ~w(review reading original) do
    pane = String.to_existing_atom(pane)

    {:noreply,
     if(pane in panes(socket.assigns.original), do: assign(socket, :pane, pane), else: socket)}
  end

  defp event("close", _params, socket), do: {:noreply, assign(socket, :open, nil)}

  defp event("next", _params, socket),
    do: {:noreply, assign(socket, :open, next_open(socket.assigns, socket.assigns.open))}

  defp event("choose", %{"kind" => kind}, socket) do
    case Enum.find(Piece.kinds(), &(Atom.to_string(&1) == kind)) do
      nil -> {:noreply, socket}
      kind -> {:noreply, settle(socket, kind: kind)}
    end
  end

  defp event("fine", _params, socket), do: {:noreply, settle(socket, [])}

  defp event("aside", _params, %{assigns: %{open: id}} = socket) when id != nil do
    piece = Enum.at(socket.assigns.pieces, id)
    {:noreply, review(socket, id, aside: not piece.aside)}
  end

  defp event("aside", _params, socket), do: {:noreply, socket}

  defp event("fix", _params, %{assigns: %{open: id}} = socket) when id != nil do
    %{review: review, pieces: pieces} = socket.assigns

    case PieceDraft.initial_for(review, pieces, Enum.at(pieces, id)) do
      nil ->
        {:noreply, socket}

      initial ->
        socket = socket |> review(initial.id, kind: :vi) |> review(id, [])
        {:noreply, assign(socket, :open, next_open(socket.assigns, id))}
    end
  end

  defp event("fix", _params, socket), do: {:noreply, socket}

  defp event("import", _params, %{assigns: %{review: %{draft: draft}}} = socket)
       when draft != nil do
    %{play: play, pieces: pieces} = socket.assigns
    paragraphs = pieces |> TextFromWord.premarked() |> WordParser.paragraphs_from_text()

    case WordParser.import_content(play.id, paragraphs) do
      {:ok, _play} ->
        if socket.assigns.format == :unmarked, do: log_review(socket)

        {:noreply,
         socket
         |> push_event("text:clear", %{})
         |> put_flash(:info, gettext("Content imported successfully."))
         |> push_navigate(to: ~p"/admin/plays/#{play.id}")}

      {:error, :complete} ->
        {:noreply, put_flash(socket, :error, complete_message())}

      _not_imported ->
        {:noreply, put_flash(socket, :error, gettext("The text was not imported."))}
    end
  end

  defp event("import", _params, socket), do: {:noreply, socket}

  defp log_review(socket) do
    play = socket.assigns.play

    ActivityLog.log!(%{
      user_id: socket.assigns.current_user.id,
      play_id: play.id,
      action: "review",
      resource_type: "play",
      resource_id: play.id,
      metadata: Map.put(TextFromWord.summary(socket.assigns.pieces), :format, "unmarked text")
    })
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

  defp bookmarked(pieces, marks) do
    pieces = List.to_tuple(pieces)

    for {id, text} <- Enum.take(marks, 10_000),
        is_integer(id) and id >= 0 and id < tuple_size(pieces),
        elem(pieces, id).text == text,
        into: MapSet.new(),
        do: id
  end

  # The open piece reaches its row through send_update, not through the rows' assigns: the
  # list of 1,700 rows would otherwise go to the browser again on every Next.
  defp sync_rows(socket) do
    %{pieces: pieces, open: open, sent_open: sent_open} = socket.assigns
    {front, body} = Enum.split_with(pieces, & &1.front_matter)
    front_rows = items(front, socket.assigns)
    body_rows = items(body, socket.assigns)
    rows = for {:row, piece} <- front_rows ++ body_rows, into: MapSet.new(), do: piece.id

    if sent_open not in [nil, open] and sent_open in rows,
      do: send_update(PlayTextRow, id: sent_open, open: nil)

    if open in rows, do: send_update(PlayTextRow, id: open, open: opened(socket.assigns, open))

    assign(socket,
      front_rows: front_rows,
      body_rows: body_rows,
      chips: chips(socket.assigns),
      bookmark_list: bookmark_list(socket.assigns),
      sent_open: open
    )
  end

  defp opened(%{pieces: pieces, paragraphs: paragraphs, review: review}, id) do
    piece = Enum.at(pieces, id)

    %{
      runs: Enum.at(paragraphs, piece.line).runs,
      initial: PieceDraft.initial_for(review, pieces, piece)
    }
  end

  defp panes(nil), do: [:review, :reading]
  defp panes(_original), do: [:review, :reading, :original]

  defp pane_label(:review, _original), do: gettext("Review")
  defp pane_label(:reading, _original), do: gettext("Reading view")
  defp pane_label(:original, original), do: gettext("Original: %{title}", title: original.title)

  defp beside(_pieces, nil), do: %{}
  defp beside(pieces, original), do: OriginalRows.align(pieces, original.divisions)

  @fold_from 12
  @context 2

  defp items(pieces, %{fold?: false}), do: Enum.map(pieces, &{:row, &1})

  defp items(pieces, assigns) do
    near =
      for piece <- pieces,
          shown?(assigns, piece),
          id <- (piece.id - @context)..(piece.id + @context),
          into: MapSet.new(),
          do: id

    pieces
    |> Enum.chunk_by(&(&1.id in near))
    |> Enum.flat_map(fn [first | _] = run ->
      if first.id in near or length(run) < @fold_from,
        do: Enum.map(run, &{:row, &1}),
        else: [{:fold, run}]
    end)
  end

  defp shown?(assigns, piece) do
    Piece.is_heading(piece.kind) or piece.id == assigns.open or piece.id in assigns.bookmarks or
      piece.id in assigns.unfolded or PieceDraft.to_look_at?(assigns.review, piece)
  end

  defp chips(assigns) do
    {counts, _heading} =
      Enum.reduce(assigns.pieces, {%{}, nil}, fn piece, {counts, heading} ->
        cond do
          Piece.is_heading(piece.kind) and not piece.front_matter ->
            {Map.put(counts, piece.id, 0), piece.id}

          heading && PieceDraft.to_look_at?(assigns.review, piece) ->
            {Map.update!(counts, heading, &(&1 + 1)), heading}

          true ->
            {counts, heading}
        end
      end)

    for piece <- assigns.pieces, count = counts[piece.id], do: {piece, count}
  end

  defp bookmark_list(assigns) do
    {places, _place} =
      Enum.map_reduce(assigns.pieces, {nil, nil}, fn piece, {act, scene} ->
        place =
          case piece.kind do
            :act -> {piece, nil}
            :scene -> {act, piece}
            _kind -> {act, scene}
          end

        {place, place}
      end)

    places = List.to_tuple(places)

    for id <- Enum.sort(assigns.bookmarks) do
      where =
        places
        |> elem(id)
        |> Tuple.to_list()
        |> Enum.reject(&is_nil/1)
        |> Enum.map_join(" · ", &InlineMarkup.plain(&1.text))

      {Enum.at(assigns.pieces, id), where}
    end
  end

  defp next_open(assigns, from) do
    from = from || -1

    found =
      Enum.find(assigns.pieces, &(&1.id > from and PieceDraft.to_look_at?(assigns.review, &1))) ||
        Enum.find(assigns.pieces, &PieceDraft.to_look_at?(assigns.review, &1))

    found && found.id
  end

  defp settle(%{assigns: %{open: nil}} = socket, _changes), do: socket

  defp settle(%{assigns: %{open: id}} = socket, changes) do
    to_look_at? =
      PieceDraft.to_look_at?(socket.assigns.review, Enum.at(socket.assigns.pieces, id))

    socket = review(socket, id, changes)
    assign(socket, :open, if(to_look_at?, do: next_open(socket.assigns, id)))
  end

  defp review(socket, id, changes) do
    pieces = TextFromWord.review(socket.assigns.pieces, id, changes)

    socket
    |> assign_pieces(pieces)
    |> push_event("text:keep", %{corrections: KeptReview.corrections(pieces)})
  end

  attr :items, :list, required: true
  attr :pane, :atom, required: true
  attr :beside, :map, required: true
  attr :crowded, :any, required: true
  attr :review, :map, required: true
  attr :bookmarks, :any, required: true

  defp rows(assigns) do
    ~H"""
    <%= for item <- @items do %>
      <%= case item do %>
        <% {:row, piece} -> %>
          <.live_component
            module={PlayTextRow}
            id={piece.id}
            piece={piece}
            pane={@pane}
            bookmarked={piece.id in @bookmarks}
            crowded={MapSet.member?(@crowded, piece.line)}
            doubt={Piece.doubt?(piece)}
            {PieceDraft.on_piece(@review, piece)}
            original={@beside[piece.id]}
          />
        <% {:fold, [first | _] = run} -> %>
          <button
            type="button"
            data-fold
            phx-click="unfold"
            phx-value-from={first.id}
            phx-value-to={List.last(run).id}
            class="col-span-full my-1 cursor-pointer pl-8 text-left font-sans text-xs italic text-base-content/70 hover:text-primary"
          >
            {ngettext("… 1 line with no doubt", "… %{count} lines with no doubt", length(run))}
          </button>
      <% end %>
    <% end %>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.page>
      <.page_header>
        {gettext("Text from Word")}
        <:subtitle>
          {gettext(
            "Drop the play's .docx, premarked or as it was typed: Playcode reads it into pieces, beside the play they make. Nothing is stored until you import."
          )}
        </:subtitle>
      </.page_header>

      <div
        id="text"
        phx-hook="TextReview"
        data-play={@play.id}
      >
        <section
          class="card mb-4 grid gap-2 border border-base-300 bg-base-100 p-3 text-sm"
          aria-label={gettext("The .docx")}
          phx-drop-target={@uploads.docx.ref}
        >
          <form id="text-upload" phx-change="validate_upload">
            <label class="btn btn-sm btn-ghost border-base-300 has-[:focus-visible]:outline has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-primary">
              <.icon name="hero-arrow-up-tray" class="size-4" />
              {gettext("Drop or choose the .docx")}
              <.live_file_input upload={@uploads.docx} class="sr-only" />
            </label>
            <span class="ml-2 text-base-content/70">
              {gettext("premarked with {P} {V} {AC}…, or as typed, with no tags")}
            </span>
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
          <details>
            <summary class="link w-fit">{gettext("or paste the text")}</summary>
            <form id="text-paste" phx-submit="paste" class="mt-2 grid gap-2">
              <label for="text-paste-text" class="sr-only">{gettext("The text")}</label>
              <textarea
                id="text-paste-text"
                name="text"
                spellcheck="false"
                class="textarea h-40 w-full font-mono text-xs"
              ></textarea>
              <button type="submit" class="btn btn-sm w-fit">{gettext("Read the text")}</button>
            </form>
          </details>
          <p :if={@too_long?} role="alert" class="text-error">
            {gettext("The text is too long to read.")}
          </p>
          <div
            :if={@waiting}
            id="text-waiting"
            role="alert"
            class="grid gap-2 rounded-sm border-l-4 border-warning bg-warning/10 p-2"
          >
            <p>
              {gettext(
                "%{name} would replace the text you are reviewing. Its review would be lost: %{reviewed}, %{bookmarks}.",
                name: @waiting.name,
                reviewed: ngettext("1 reviewed piece", "%{count} reviewed pieces", reviewed(@pieces)),
                bookmarks: ngettext("1 bookmark", "%{count} bookmarks", MapSet.size(@bookmarks))
              )}
            </p>
            <p class="flex flex-wrap gap-2">
              <button type="button" phx-click="replace" class="btn btn-sm btn-outline btn-error">
                {gettext("Replace the review")}
              </button>
              <button type="button" phx-click="keep" class="btn btn-sm btn-primary">
                {gettext("Keep reviewing")}
              </button>
            </p>
          </div>
          <p :if={@paragraphs} id="text-read-as" class="flex flex-wrap items-center gap-2">
            <span>
              {if @tags == 0,
                do: gettext("No tags found."),
                else: ngettext("1 tag found.", "%{count} tags found.", @tags)}
            </span>
            <span>{gettext("Read as:")}</span>
            <span class="join">
              <button
                :for={
                  {format, label} <- [premarked: gettext("Premarked"), unmarked: gettext("Unmarked")]
                }
                type="button"
                phx-click="read_as"
                phx-value-format={format}
                aria-pressed={to_string(@format == format)}
                class={["btn btn-xs join-item", @format == format && "btn-primary"]}
              >
                {label}
              </button>
            </span>
          </p>
        </section>

        <section
          :if={@review.draft}
          id="text-summary"
          aria-label={gettext("Summary")}
          class="card mb-4 grid gap-2 border border-base-300 bg-base-100 p-3 text-sm"
        >
          <p class="flex flex-wrap items-center gap-x-4 gap-y-1">
            <span class="font-semibold">
              {ngettext("1 act", "%{count} acts", @review.draft.summary.acts)}
            </span>
            <span>{ngettext("1 scene", "%{count} scenes", @review.draft.summary.scenes)}</span>
            <span>{ngettext("1 verse", "%{count} verses", @review.draft.summary.verses)}</span>
            <span :if={@doubts > 0} class="badge badge-warning badge-sm font-semibold">
              {ngettext("1 doubt", "%{count} doubts", @doubts)}
            </span>
            <span :if={@warnings > 0} class="badge badge-error badge-sm font-semibold">
              {ngettext("1 warning", "%{count} warnings", @warnings)}
            </span>
            <span :if={@warnings == 0} class="text-success">{gettext("No warnings.")}</span>
            <span>
              {ngettext("1 reviewed", "%{count} reviewed", reviewed(@pieces))}
            </span>
          </p>
          <p :if={@format == :unmarked} class="border-l-4 border-info pl-2">
            {gettext(
              "Only the rules have read this text: what carries no doubt is not checked, so read the play through."
            )}
          </p>
          <ul aria-label={gettext("Speeches by speaker")} class="flex flex-wrap gap-1">
            <li
              :for={{speaker, count} <- @review.draft.summary.speakers}
              class={["badge badge-sm max-w-64 gap-1", count == 1 && "badge-warning badge-outline"]}
              title={InlineMarkup.plain(speaker)}
            >
              <span class="truncate"><.inline_content text={speaker} /></span>
              <span class="text-base-content/70">{count}</span>
            </li>
          </ul>
          <div class="flex flex-wrap items-center gap-4">
            <button
              id="text-import"
              type="button"
              phx-click="import"
              class="btn btn-primary btn-sm"
              disabled={@review.errors != %{}}
            >
              {gettext("Import and replace the text")}
            </button>
            <p class="max-w-prose text-base-content/80">
              {gettext(
                "Replaces the play's text, its characters and their notes. Keeps the play's details, editors, sources, bibliography, witnesses, places, performances and the paratexts typed by hand. Warnings do not stop the import: an unrecognised line is stored, to correct in the content editor."
              )}
            </p>
          </div>
        </section>

        <section
          :if={@pieces != []}
          class="card flex h-dvh flex-col border border-base-300 bg-base-100 p-3"
          aria-labelledby="text-rows-label"
        >
          <div
            id="text-bar"
            class="mb-1 shrink-0"
          >
            <div class="mb-2 flex flex-wrap items-center gap-x-4 gap-y-2 text-sm">
              <h2 id="text-rows-label" class="font-semibold">
                {if @format == :unmarked,
                  do: gettext("The play as the rules read it"),
                  else: gettext("The play as tagged")}
              </h2>
              <button
                id="text-next"
                type="button"
                phx-click="next"
                class="btn btn-xs"
                disabled={@to_look_at == 0}
              >
                {gettext("Next (%{count})", count: @to_look_at)}
                <kbd class="kbd kbd-xs text-base-content">N</kbd>
              </button>
              <details id="text-bookmarks" class="dropdown">
                <summary class="btn btn-xs">
                  ★ {ngettext("1 bookmark", "%{count} bookmarks", MapSet.size(@bookmarks))}
                  <kbd class="kbd kbd-xs text-base-content">'</kbd>
                </summary>
                <div class="dropdown-content z-10 mt-1 grid w-80 max-w-[80vw] gap-1 rounded-box border border-base-300 bg-base-100 p-2 shadow">
                  <button
                    :for={{piece, where} <- @bookmark_list}
                    type="button"
                    phx-click="open"
                    phx-value-id={piece.id}
                    class="grid cursor-pointer rounded px-2 py-1 text-left hover:bg-base-200"
                  >
                    <span :if={where != ""} class="text-xs text-base-content/70">{where}</span>
                    <span class="truncate">{InlineMarkup.plain(piece.text)}</span>
                  </button>
                  <p class="px-2 text-xs text-base-content/70">
                    {gettext("On the open piece: M. To the next bookmark: '")}
                  </p>
                </div>
              </details>
              <label class="flex items-center gap-1">
                <input
                  id="text-fold"
                  type="checkbox"
                  class="checkbox checkbox-xs"
                  checked={not @fold?}
                  phx-click="fold"
                />
                {gettext("Show every line")}
              </label>
              <span class="text-base-content/70">{gettext("A click on any piece opens it.")}</span>
            </div>
            <nav
              id="text-goto"
              aria-label={gettext("Go to")}
              class="mb-2 flex flex-wrap items-center gap-1 text-xs"
            >
              <span class="font-semibold">{gettext("Go to")}</span>
              <button
                :for={{heading, count} <- @chips}
                type="button"
                phx-click="open"
                phx-value-id={heading.id}
                class="badge badge-outline badge-sm cursor-pointer whitespace-nowrap"
              >
                {heading.text |> InlineMarkup.plain() |> String.slice(0, 30)}
                <span :if={count > 0} class="font-bold text-warning">{count}</span>
              </button>
            </nav>
            <div
              id="text-panes"
              role="group"
              aria-label={gettext("Panes")}
              class="mb-1 flex flex-wrap items-center gap-1 text-sm"
            >
              <button
                :for={pane <- panes(@original)}
                type="button"
                phx-click="pane"
                phx-value-pane={pane}
                aria-pressed={to_string(@pane == pane)}
                class={[
                  "btn btn-xs",
                  @pane == pane && "btn-primary",
                  pane == :review && "lg:hidden",
                  (pane == :reading and @pane == :review) && "lg:btn-primary"
                ]}
              >
                {pane_label(pane, @original)}
              </button>
            </div>
          </div>
          <div
            id="text-rows"
            tabindex="0"
            role="region"
            aria-labelledby="text-rows-label"
            class="min-h-64 flex-1 overflow-y-auto rounded border border-base-300 bg-base-200 py-2 pr-3 pl-2 font-serif"
          >
            <section
              :if={@front_rows != []}
              id="text-front-matter"
              aria-labelledby="text-front-matter-label"
              class="mb-3 grid grid-cols-[1.5rem_minmax(0,1fr)] text-base-content/70 lg:grid-cols-[1.5rem_minmax(0,1fr)_minmax(0,1fr)]"
            >
              <h3
                id="text-front-matter-label"
                class="col-span-full pl-6 font-sans text-xs uppercase tracking-wide"
              >
                {gettext("Front matter")}
              </h3>
              <.rows
                items={@front_rows}
                pane={@pane}
                beside={@beside}
                crowded={@crowded}
                review={@review}
                bookmarks={@bookmarks}
              />
            </section>
            <div class="grid grid-cols-[1.5rem_minmax(0,1fr)] lg:grid-cols-[1.5rem_minmax(0,1fr)_minmax(0,1fr)]">
              <.rows
                items={@body_rows}
                pane={@pane}
                beside={@beside}
                crowded={@crowded}
                review={@review}
                bookmarks={@bookmarks}
              />
            </div>
          </div>
        </section>
      </div>
    </.page>
    """
  end

  defp upload_error(:not_accepted), do: gettext("Only .docx files are accepted.")
  defp upload_error(:too_large), do: gettext("The file is over 10 MB.")
  defp upload_error(:too_many_files), do: gettext("One file at a time.")
  defp upload_error(error), do: inspect(error)
end
