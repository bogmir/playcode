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
  alias Playcode.Export.StaticSite.Edition

  alias Playcode.Import.{
    Docx,
    KeptReview,
    OriginalRows,
    Piece,
    PieceDraft,
    TextFromWord,
    WordLayout,
    WordParser
  }

  require Piece
  alias Playcode.PlayContent.{InlineMarkup, Stanzas}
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
       |> assign(
         paragraphs: nil,
         format: :unmarked,
         tags: 0,
         open: nil,
         at: nil,
         said: nil,
         flash?: false,
         flashes: 0,
         sent_rows: %{}
       )
       |> stream_configure(:front_rows, dom_id: & &1.id)
       |> stream_configure(:body_rows, dom_id: & &1.id)
       |> assign(too_long?: false, waiting: nil)
       |> assign(
         pane: :review,
         bookmarks: %{},
         noting: false,
         unfolded: MapSet.new(),
         fold?: false
       )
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
    if reviewed(socket.assigns.pieces) > 0 or map_size(socket.assigns.bookmarks) > 0,
      do: assign(socket, :waiting, %{name: name, paragraphs: paragraphs}),
      else: read(socket, paragraphs)
  end

  defp reviewed(pieces), do: Enum.count(pieces, & &1.reviewed)

  defp read(socket, paragraphs) do
    {format, tags} = TextFromWord.format(paragraphs)

    socket
    |> assign(
      paragraphs: paragraphs,
      format: format,
      tags: tags,
      open: nil,
      at: nil,
      too_long?: false,
      said: nil,
      waiting: nil
    )
    |> assign(bookmarks: %{}, noting: false, unfolded: MapSet.new(), fold?: false)
    |> assign_pieces(TextFromWord.read(format, paragraphs, socket.assigns.play.language))
    |> push_event("text:keep", %{
      format: format,
      paragraphs: paragraphs,
      corrections: [],
      bookmarks: []
    })
  end

  defp assign_pieces(socket, pieces) do
    socket
    |> assign(pieces: pieces, doubts: Enum.count(pieces, &Piece.doubt?/1))
    |> assign_review(PieceDraft.build(pieces, socket.assigns.play))
  end

  defp assign_review(socket, review) do
    pieces = socket.assigns.pieces

    assign(socket,
      review: review,
      beside: beside(pieces, socket.assigns.original),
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

    marks =
      for %{"id" => id, "text" => text} = mark <- List.wrap(params["bookmarks"]),
          do: {id, text, note(mark["note"])}

    case KeptReview.restore(format, paragraphs, corrections, socket.assigns.play.language) do
      {:ok, paragraphs, pieces} ->
        {_format, tags} = TextFromWord.format(paragraphs)

        {:noreply,
         socket
         |> assign(
           paragraphs: paragraphs,
           format: format,
           tags: tags,
           open: nil,
           at: nil,
           said: nil,
           fold?: false
         )
         |> assign(bookmarks: bookmarked(pieces, marks), noting: false, unfolded: MapSet.new())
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

  defp event("open", %{"id" => id}, socket) do
    case piece_id(socket, id) do
      nil -> {:noreply, socket}
      id -> {:noreply, open_line(socket, id)}
    end
  end

  defp event("download", _params, socket) do
    %{play: play, pieces: pieces} = socket.assigns
    docx = pieces |> TextFromWord.premarked() |> String.split("\n") |> Docx.from_lines()

    {:noreply,
     push_event(socket, "text:download", %{
       name: "#{play.code} premarked.docx",
       data: Base.encode64(docx)
     })}
  end

  defp event("bookmark", %{"id" => id}, socket) do
    case piece_id(socket, id) do
      nil ->
        {:noreply, socket}

      id ->
        if Map.has_key?(socket.assigns.bookmarks, id),
          do: {:noreply, keep_bookmarks(socket, Map.delete(socket.assigns.bookmarks, id))},
          else: {:noreply, assign(socket, :noting, id == socket.assigns.open)}
    end
  end

  defp event("keep_bookmark", %{"note" => note}, %{assigns: %{open: id}} = socket)
       when is_integer(id) do
    {:noreply, keep_bookmarks(socket, Map.put(socket.assigns.bookmarks, id, note(note)))}
  end

  defp event("keep_bookmark", _params, socket), do: {:noreply, socket}

  defp event("cancel_note", _params, socket), do: {:noreply, assign(socket, :noting, false)}

  defp event("next_bookmark", _params, socket) do
    marks = socket.assigns.bookmarks |> Map.keys() |> Enum.sort()
    from = place(socket.assigns) || -1
    {:noreply, open_line(socket, Enum.find(marks, &(&1 > from)) || List.first(marks))}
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

  defp event("close", _params, socket), do: {:noreply, open_line(socket, nil)}

  defp event("next", _params, socket),
    do: {:noreply, open_line(socket, next_open(socket.assigns, place(socket.assigns)))}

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

  defp event("stanza", _params, %{assigns: %{open: id}} = socket) when id != nil do
    piece = Enum.at(socket.assigns.pieces, id)
    {:noreply, review(socket, id, stanza: not piece.stanza)}
  end

  defp event("stanza", _params, socket), do: {:noreply, socket}

  defp event("stanza_type", %{"stanza_type" => type}, %{assigns: %{open: id}} = socket)
       when id != nil do
    if type in ["" | Stanzas.types()],
      do: {:noreply, review(socket, id, stanza_type: if(type != "", do: type))},
      else: {:noreply, socket}
  end

  defp event("stanza_type", _params, socket), do: {:noreply, socket}

  defp event("fill_stanza", _params, %{assigns: %{open: id}} = socket) when id != nil do
    pieces = TextFromWord.fill_stanza_type(socket.assigns.pieces, id)

    {:noreply,
     socket
     |> assign(pieces: pieces, doubts: Enum.count(pieces, &Piece.doubt?/1))
     |> assign_review(socket.assigns.review)
     |> flash_rows()
     |> push_event("text:keep", %{corrections: KeptReview.corrections(pieces)})}
  end

  defp event("fill_stanza", _params, socket), do: {:noreply, socket}

  defp event("fix", _params, %{assigns: %{open: id}} = socket) when id != nil do
    %{review: review, pieces: pieces} = socket.assigns

    case PieceDraft.initial_for(review, pieces, Enum.at(pieces, id)) do
      nil ->
        {:noreply, socket}

      initial ->
        socket = socket |> review(initial.id, kind: :vi) |> review(id, [])
        {:noreply, open_line(socket, next_open(socket.assigns, id))}
    end
  end

  defp event("fix", _params, socket), do: {:noreply, socket}

  defp event("import", _params, %{assigns: %{review: %{draft: draft}}} = socket)
       when draft != nil do
    %{play: play, pieces: pieces} = socket.assigns
    paragraphs = pieces |> TextFromWord.premarked() |> WordParser.paragraphs_from_text()

    case WordParser.import_content(play.id, paragraphs,
           stanza_types: TextFromWord.stanza_types(pieces)
         ) do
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

    for {id, text, note} <- Enum.take(marks, 10_000),
        is_integer(id) and id >= 0 and id < tuple_size(pieces),
        elem(pieces, id).text == text,
        into: %{},
        do: {id, note}
  end

  defp note(note) when is_binary(note), do: note |> String.trim() |> String.slice(0, 200)
  defp note(_note), do: ""

  defp keep_bookmarks(socket, bookmarks) do
    kept =
      for {id, note} <- Enum.sort(bookmarks),
          do: %{id: id, text: Enum.at(socket.assigns.pieces, id).text, note: note}

    socket
    |> assign(bookmarks: bookmarks, noting: false)
    |> push_event("text:keep", %{bookmarks: kept})
  end

  # A row is sent to the browser again only when what it shows changed: Next, a review or
  # a bookmark costs the rows it touches, not the 1,700 shown.
  defp sync_rows(socket) do
    {front, body} = Enum.split_with(socket.assigns.pieces, & &1.front_matter)
    front_rows = row_items(front, socket.assigns)
    body_rows = row_items(body, socket.assigns)

    socket
    |> stream_rows(:front_rows, front_rows)
    |> stream_rows(:body_rows, body_rows)
    |> assign(
      front?: front_rows != [],
      chips: chips(socket.assigns),
      bookmark_list: bookmark_list(socket.assigns),
      flash?: false
    )
  end

  defp row_items(pieces, assigns) do
    for item <- items(pieces, assigns) do
      case item do
        {:row, piece} ->
          %{id: "row-#{piece.id}", row: row_attrs(piece, assigns)}

        {:fold, [first | _] = run} ->
          %{
            id: "fold-#{first.id}",
            fold: %{from: first.id, to: List.last(run).id, count: length(run)}
          }
      end
    end
  end

  defp row_attrs(piece, assigns) do
    Map.merge(
      %{
        piece: piece,
        pane: assigns.pane,
        bookmark: assigns.bookmarks[piece.id],
        doubt: Piece.doubt?(piece),
        original: assigns.beside[piece.id],
        open: if(piece.id == assigns.open, do: opened(assigns, piece.id))
      },
      PieceDraft.on_piece(assigns.review, piece)
    )
  end

  defp stream_rows(socket, name, items) do
    sent = Map.get(socket.assigns.sent_rows, name)

    socket =
      if sent && Enum.map(sent, & &1.id) == Enum.map(items, & &1.id) do
        changed = socket.assigns.flash?

        for {was, item} <- Enum.zip(sent, items), was != item, reduce: socket do
          socket ->
            item = if changed and shown_changed?(was, item), do: changed(item, socket), else: item
            stream_insert(socket, name, item)
        end
      else
        stream(socket, name, items, reset: true)
      end

    update(socket, :sent_rows, &Map.put(&1, name, items))
  end

  defp shown_changed?(%{row: was}, %{row: row}),
    do: Map.delete(was, :open) != Map.delete(row, :open)

  defp shown_changed?(_was, _item), do: false

  defp changed(%{row: row} = item, socket),
    do: %{item | row: Map.put(row, :changed, socket.assigns.flashes)}

  defp changed(item, _socket), do: item

  defp opened(%{pieces: pieces, paragraphs: paragraphs, review: review, noting: noting}, id) do
    piece = Enum.at(pieces, id)

    %{
      runs: Enum.at(paragraphs, piece.line).runs,
      initial: PieceDraft.initial_for(review, pieces, piece),
      noting: noting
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
    Piece.is_heading(piece.kind) or piece.reviewed or piece.id == assigns.open or
      Map.has_key?(assigns.bookmarks, piece.id) or piece.id in assigns.unfolded or
      PieceDraft.to_look_at?(assigns.review, piece)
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

    {chips, _place} =
      assigns.pieces
      |> Enum.filter(&Map.has_key?(counts, &1.id))
      |> Enum.map_reduce({0, 0}, fn piece, {act, scene} ->
        {label, place} = chip_label(piece, act, scene)
        {{piece, label, counts[piece.id]}, place}
      end)

    chips
  end

  defp chip_label(%{kind: :act} = piece, act, scene) do
    if WordParser.sceneless_type?(WordParser.division_type(InlineMarkup.plain(piece.text))),
      do: {heading_words(piece), {act, scene}},
      else: {Edition.roman(act + 1), {act + 1, 0}}
  end

  defp chip_label(piece, act, scene) when act > 0 do
    if WordParser.scene_heading?(InlineMarkup.plain(piece.text)),
      do: {"#{Edition.roman(act)}.#{scene + 1}", {act, scene + 1}},
      else: {heading_words(piece), {act, scene}}
  end

  defp chip_label(piece, act, scene), do: {heading_words(piece), {act, scene}}

  defp heading_words(piece), do: piece.text |> InlineMarkup.plain() |> String.slice(0, 30)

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

    for {id, note} <- Enum.sort(assigns.bookmarks) do
      where =
        places
        |> elem(id)
        |> Tuple.to_list()
        |> Enum.reject(&is_nil/1)
        |> Enum.map_join(" · ", &InlineMarkup.plain(&1.text))

      {Enum.at(assigns.pieces, id), where, note}
    end
  end

  defp next_open(assigns, from) do
    from = from || -1

    found =
      Enum.find(assigns.pieces, &(&1.id > from and PieceDraft.to_look_at?(assigns.review, &1))) ||
        Enum.find(assigns.pieces, &PieceDraft.to_look_at?(assigns.review, &1))

    found && found.id
  end

  defp open_line(socket, nil), do: assign(socket, open: nil, noting: false)
  defp open_line(socket, id), do: assign(socket, open: id, at: id, noting: false)

  defp place(assigns), do: assigns.open || assigns.at

  defp settle(%{assigns: %{open: nil}} = socket, _changes), do: socket

  defp settle(%{assigns: %{open: id}} = socket, changes) do
    to_look_at? =
      PieceDraft.to_look_at?(socket.assigns.review, Enum.at(socket.assigns.pieces, id))

    socket = review(socket, id, changes)
    open_line(socket, if(to_look_at?, do: next_open(socket.assigns, id)))
  end

  # The kind shows at once; the play it makes (numbers, warnings), 300 ms for a long play,
  # follows from handle_async/3. Import reads the pieces, never this draft.
  defp review(socket, id, changes) do
    %{pieces: before, play: play} = socket.assigns
    pieces = TextFromWord.review(before, id, changes)

    socket =
      socket
      |> assign(pieces: pieces, doubts: Enum.count(pieces, &Piece.doubt?/1))
      |> assign(said: said(Enum.at(before, id), Enum.at(pieces, id)))
      |> flash_rows()
      |> push_event("text:keep", %{corrections: KeptReview.corrections(pieces)})

    if same_text?(Enum.at(before, id), Enum.at(pieces, id)),
      do: assign_review(socket, socket.assigns.review),
      else:
        socket
        |> cancel_async(:review)
        |> start_async(:review, fn -> PieceDraft.build(pieces, play) end)
  end

  defp same_text?(was, piece),
    do: {was.kind, was.aside, was.stanza} == {piece.kind, piece.aside, piece.stanza}

  defp said(was, piece) do
    if was.kind != piece.kind,
      do: %{id: piece.id, line: piece.line + 1, from: was.kind, to: piece.kind, moved: 0}
  end

  defp flash_rows(socket), do: assign(socket, flash?: true, flashes: socket.assigns.flashes + 1)

  @impl true
  def handle_async(:review, {:ok, review}, socket) do
    before = socket.assigns.review

    socket =
      case socket.assigns.said do
        %{id: id} = said ->
          moved =
            Enum.count(
              socket.assigns.pieces,
              &(&1.id != id and before.numbers[&1.id] != review.numbers[&1.id])
            )

          assign(socket, :said, %{said | moved: said.moved + moved})

        nil ->
          socket
      end

    {:noreply, socket |> assign_review(review) |> flash_rows() |> sync_rows()}
  end

  def handle_async(:review, {:exit, reason}, _socket), do: exit(reason)

  attr :id, :string, required: true
  attr :rows, :any, required: true

  defp rows(assigns) do
    ~H"""
    <div id={@id} phx-update="stream">
      <%= for {dom_id, item} <- @rows do %>
        <PlayTextRow.row :if={item[:row]} {item.row} />
        <button
          :if={item[:fold]}
          id={dom_id}
          type="button"
          data-fold
          phx-click="unfold"
          phx-value-from={item.fold.from}
          phx-value-to={item.fold.to}
          class="my-1 cursor-pointer pl-8 text-left font-sans text-xs italic text-base-content/70 hover:text-primary"
        >
          {ngettext("… 1 line with no doubt", "… %{count} lines with no doubt", item.fold.count)}
        </button>
      <% end %>
    </div>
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
                bookmarks: ngettext("1 bookmark", "%{count} bookmarks", map_size(@bookmarks))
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
          <div :if={@paragraphs} class="flex flex-wrap items-center gap-x-4 gap-y-1">
            <p id="text-format">
              <%= if @format == :premarked do %>
                {gettext("Premarked: every line as you tagged it.")}
                <span class="text-base-content/70">{ngettext("1 tag", "%{count} tags", @tags)}</span>
              <% else %>
                {gettext("No tags: Playcode tagged it with its rules.")}
              <% end %>
            </p>
            <button
              id="text-download"
              type="button"
              phx-click="download"
              class="btn btn-xs"
              disabled={@pieces == []}
            >
              <.icon name="hero-arrow-down-tray" class="size-4" />
              {gettext("Download premarked .docx")}
            </button>
          </div>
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
          class="card flex h-[calc(100dvh-3rem)] flex-col border border-base-300 bg-base-100 p-3"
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
                  ★ {ngettext("1 bookmark", "%{count} bookmarks", map_size(@bookmarks))}
                  <kbd class="kbd kbd-xs text-base-content">'</kbd>
                </summary>
                <div class="dropdown-content z-10 mt-1 grid w-80 max-w-[80vw] gap-1 rounded-box border border-base-300 bg-base-100 p-2 shadow">
                  <button
                    :for={{piece, where, note} <- @bookmark_list}
                    type="button"
                    phx-click="open"
                    phx-value-id={piece.id}
                    class="grid cursor-pointer rounded px-2 py-1 text-left hover:bg-base-200"
                  >
                    <span :if={where != ""} class="text-xs text-base-content/70">{where}</span>
                    <span class="truncate">{InlineMarkup.plain(piece.text)}</span>
                    <span :if={note != ""} class="text-xs text-primary">{note}</span>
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
            <p
              :if={@said}
              id="text-said"
              role="status"
              class="mb-2 text-sm font-semibold text-success"
            >
              {gettext("Line %{line}: %{from} became %{to}.",
                line: @said.line,
                from: PlayTextRow.kind_label(@said.from),
                to: PlayTextRow.kind_label(@said.to)
              )}
              <span :if={@said.moved > 0}>
                {ngettext("1 line number changed.", "%{count} line numbers changed.", @said.moved)}
              </span>
            </p>
            <nav
              id="text-goto"
              aria-label={gettext("Go to")}
              class="mb-2 flex flex-wrap items-center gap-1 text-xs"
            >
              <span class="font-semibold">{gettext("Go to")}</span>
              <button
                :for={{heading, label, count} <- @chips}
                type="button"
                data-goto={"row-#{heading.id}"}
                class="badge badge-outline badge-sm cursor-pointer whitespace-nowrap"
              >
                {label}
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
              :if={@front?}
              id="text-front-matter"
              aria-labelledby="text-front-matter-label"
              class="mb-3 text-base-content/70"
            >
              <h3
                id="text-front-matter-label"
                class="pl-6 font-sans text-xs uppercase tracking-wide"
              >
                {gettext("Front matter")}
              </h3>
              <.rows id="text-front-rows" rows={@streams.front_rows} />
            </section>
            <.rows id="text-body-rows" rows={@streams.body_rows} />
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
