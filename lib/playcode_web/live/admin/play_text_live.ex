defmodule PlaycodeWeb.Admin.PlayTextLive do
  @moduledoc """
  /admin/plays/:id/text, Text from Word: a play's .docx, premarked or typed with no tags,
  or its pasted text, read into pieces (`UnmarkedText`), each on a row of its own. The
  rules' doubts and the import's warnings (`PieceDraft`) mark their rows; a click opens any
  piece to correct it, and the import replaces the play's text with the premarked text the
  pieces come to. Only while the play is a draft.

  The review lives in the browser (the `.TextReview` hook) until it is imported.
  """

  use PlaycodeWeb, :live_view

  import PlaycodeWeb.Components.PlayText, only: [inline_content: 1]

  alias Playcode.{ActivityLog, Catalogue}
  alias Playcode.Import.{PieceDraft, UnmarkedText, WordLayout, WordParser}
  alias Playcode.PlayContent.InlineMarkup

  @max_bytes 5_000_000

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    play = Catalogue.get_play_with_all!(id)

    if play.is_complete do
      {:ok,
       socket
       |> put_flash(:error, gettext("A complete play's text is not replaced from Word."))
       |> push_navigate(to: ~p"/admin/plays/#{play.id}")}
    else
      {:ok,
       socket
       |> assign(:page_title, "#{play.title} — #{gettext("Text from Word")}")
       |> assign(:play, play)
       |> assign(:play_context, %{play: play, active_tab: :text})
       |> assign(paragraphs: nil, format: :unmarked, tags: 0, open: nil, too_long?: false)
       |> assign(:pane, :reading)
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
          {:noreply, read(socket, paragraphs)}

        _not_read ->
          {:noreply, put_flash(socket, :error, gettext("Only .docx files are accepted."))}
      end
    else
      {:noreply, socket}
    end
  end

  defp read(socket, paragraphs) do
    {format, tags} = UnmarkedText.format(paragraphs)

    socket
    |> assign(paragraphs: paragraphs, format: format, tags: tags, open: nil, too_long?: false)
    |> assign_pieces(UnmarkedText.read(format, paragraphs))
    |> push_event("text:keep", %{format: format, paragraphs: paragraphs, corrections: []})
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
      doubts: Enum.count(pieces, &UnmarkedText.doubt?/1),
      warnings: Enum.count(pieces, &PieceDraft.open_warning?(review, &1))
    )
  end

  @impl true
  def handle_event("validate_upload", _params, socket), do: {:noreply, socket}

  def handle_event("paste", %{"text" => text}, socket) when is_binary(text) do
    cond do
      byte_size(text) > @max_bytes -> {:noreply, assign(socket, :too_long?, true)}
      String.trim(text) == "" -> {:noreply, socket}
      true -> {:noreply, read(socket, WordLayout.paragraphs_from_text(text))}
    end
  end

  def handle_event("paste", _params, socket), do: {:noreply, socket}

  def handle_event(
        "restore",
        %{"format" => format, "paragraphs" => paragraphs, "corrections" => corrections},
        socket
      )
      when format in ["premarked", "unmarked"] do
    format = String.to_existing_atom(format)

    case UnmarkedText.restore(format, paragraphs, corrections) do
      {:ok, paragraphs, pieces} ->
        {_format, tags} = UnmarkedText.format(paragraphs)

        {:noreply,
         socket
         |> assign(paragraphs: paragraphs, format: format, tags: tags, open: nil)
         |> assign_pieces(pieces)}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("restore", _params, socket), do: {:noreply, socket}

  def handle_event("read_as", %{"format" => format}, %{assigns: %{paragraphs: [_ | _]}} = socket)
      when format in ["premarked", "unmarked"] do
    format = String.to_existing_atom(format)
    %{paragraphs: paragraphs, pieces: pieces} = socket.assigns
    pieces = UnmarkedText.read(format, paragraphs, UnmarkedText.kept(pieces))

    {:noreply,
     socket
     |> assign(format: format, open: nil)
     |> assign_pieces(pieces)
     |> push_event("text:keep", %{format: format, corrections: UnmarkedText.kept(pieces)})}
  end

  def handle_event("read_as", _params, socket), do: {:noreply, socket}

  def handle_event("open", %{"id" => id}, socket) do
    case piece_id(socket, id) do
      nil -> {:noreply, socket}
      id -> {:noreply, assign(socket, :open, id)}
    end
  end

  def handle_event("pane", %{"pane" => pane}, socket) when pane in ~w(review reading) do
    {:noreply, assign(socket, :pane, String.to_existing_atom(pane))}
  end

  def handle_event("close", _params, socket), do: {:noreply, assign(socket, :open, nil)}

  def handle_event("next", _params, socket),
    do: {:noreply, assign(socket, :open, next_open(socket.assigns, socket.assigns.open))}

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

  def handle_event("fix", _params, %{assigns: %{open: id}} = socket) when id != nil do
    case orphan_part_initial(
           socket.assigns.review,
           socket.assigns.pieces,
           Enum.at(socket.assigns.pieces, id)
         ) do
      nil ->
        {:noreply, socket}

      initial ->
        socket = socket |> review(initial.id, kind: :vi) |> review(id, [])
        {:noreply, assign(socket, :open, next_open(socket.assigns, id))}
    end
  end

  def handle_event("fix", _params, socket), do: {:noreply, socket}

  def handle_event("import", _params, %{assigns: %{review: %{draft: draft}}} = socket)
      when draft != nil do
    %{play: play, pieces: pieces} = socket.assigns
    paragraphs = pieces |> UnmarkedText.premarked() |> WordParser.paragraphs_from_text()

    if socket.assigns.format == :unmarked, do: log_review(socket)

    case WordParser.import_content(play.id, paragraphs) do
      {:ok, _play} ->
        {:noreply,
         socket
         |> push_event("text:clear", %{})
         |> put_flash(:info, gettext("Content imported successfully."))
         |> push_navigate(to: ~p"/admin/plays/#{play.id}")}

      _not_imported ->
        {:noreply, put_flash(socket, :error, gettext("The text was not imported."))}
    end
  end

  def handle_event("import", _params, socket), do: {:noreply, socket}

  defp log_review(socket) do
    play = socket.assigns.play

    ActivityLog.log!(%{
      user_id: socket.assigns.current_user.id,
      play_id: play.id,
      action: "review",
      resource_type: "play",
      resource_id: play.id,
      metadata: Map.put(UnmarkedText.summary(socket.assigns.pieces), :format, "unmarked text")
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

  defp to_look_at?(assigns, piece),
    do: UnmarkedText.doubt?(piece) or PieceDraft.open_warning?(assigns.review, piece)

  defp next_open(assigns, from) do
    from = from || -1

    found =
      Enum.find(assigns.pieces, &(&1.id > from and to_look_at?(assigns, &1))) ||
        Enum.find(assigns.pieces, &to_look_at?(assigns, &1))

    found && found.id
  end

  defp settle(%{assigns: %{open: nil}} = socket, _changes), do: socket

  defp settle(%{assigns: %{open: id}} = socket, changes) do
    to_look_at? = to_look_at?(socket.assigns, Enum.at(socket.assigns.pieces, id))
    socket = review(socket, id, changes)
    assign(socket, :open, if(to_look_at?, do: next_open(socket.assigns, id)))
  end

  defp review(socket, id, changes) do
    pieces = UnmarkedText.review(socket.assigns.pieces, id, changes)

    socket
    |> assign_pieces(pieces)
    |> push_event("text:keep", %{corrections: UnmarkedText.kept(pieces)})
  end

  defp orphan_part_initial(review, pieces, piece) do
    if :part_without_initial in Map.get(review.warnings, piece.id, []) do
      pieces
      |> Enum.take(piece.id)
      |> Enum.reverse()
      |> Enum.find(&UnmarkedText.spoken?(&1.kind))
      |> case do
        %{kind: :v} = verse -> verse
        _other -> nil
      end
    end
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
  defp kind_label(:stanza), do: gettext("stanza")

  defp tag(kind), do: "{#{UnmarkedText.tag(kind)}}"

  defp warning(:untagged), do: gettext("A line with no tag, stored as unrecognised")

  defp warning(:unknown_tag),
    do: gettext("A tag Playcode does not know, left in the text as typed")

  defp warning(:dropped_text), do: gettext("Text before the line's first tag, which is lost")

  defp warning(:part_without_initial),
    do: gettext("A middle or final part with no initial part before it")

  defp warning(:initial_unfinished), do: gettext("An initial part no final part closes")
  defp warning(:empty_scene), do: gettext("A scene with nothing but its heading")
  defp warning(:speaker_as_words), do: gettext("A speaker's name tagged as words")
  defp warning(:unclosed_aside), do: gettext("(( with no )): the aside is not read")
  defp warning(:refused), do: gettext("Markup Playcode cannot store: correct it to import")

  defp reason(:stage_after_heading), do: gettext("a stage direction after the heading")

  defp reason(:after_heading),
    do: gettext("after the heading, on its line: a stage direction?")

  defp reason(:act_heading), do: gettext("an act's heading")
  defp reason(:scene_heading), do: gettext("a scene's heading")
  defp reason(:all_italic), do: gettext("the whole paragraph is in italics")

  defp reason(:bracketed_entrance),
    do: gettext("opens in brackets or parentheses with an entrance or an exit")

  defp reason(:english_entrance),
    do: gettext("a line of its own opening with Enter, Exit or Exeunt")

  defp reason(:entrance_verb), do: gettext("opens with a verb of entrance or exit")
  defp reason(:whole_line_brackets), do: gettext("the whole line is in brackets")

  defp reason(:whole_line_parentheses),
    do: gettext("the whole line is in parentheses: a stage direction or an aside?")

  defp reason(:recurring_name), do: gettext("a name the text repeats at the start of its lines")

  defp reason(:capitals_set_apart),
    do: gettext("in capitals and set apart, but the text does not repeat it")

  defp reason(:set_apart_like_names),
    do: gettext("set apart as the text's names are, but it does not repeat")

  defp reason(:capitals_name), do: gettext("a name in capitals at the start of the line")
  defp reason(:italic_bracketed), do: gettext("italics in parentheses or brackets")

  defp reason(:italic_at_end),
    do: gettext("italics at the end of the line, without parentheses: a stage direction?")

  defp reason(:exit_after_tab), do: gettext("an exit after a tab, at the end of the line")

  defp reason(:after_tab),
    do: gettext("after a tab, at the end of the line: a stage direction?")

  defp reason(:in_brackets), do: gettext("in brackets")
  defp reason(:opens_aside), do: gettext("opens an aside")

  defp reason({:aside_to_dash, mark}),
    do: gettext("after “%{mark}”; where the aside ends is a guess: at the dash", mark: mark)

  defp reason({:aside_to_end, mark}),
    do:
      gettext("after “%{mark}”; where the aside ends is a guess: at the end of the speech",
        mark: mark
      )

  defp reason(:lower_parenthesis),
    do: gettext("a parenthesis in lower case at the start: a stage direction?")

  defp reason(:roman_parenthesis), do: gettext("in parentheses and not in italics: an aside?")

  defp reason(:open_parenthesis),
    do: gettext("a parenthesis opened and not closed on the line: an aside?")

  defp reason(:stage_continues),
    do: gettext("goes on with the stage direction of the line before")

  defp reason(:name_with_text),
    do:
      gettext(
        "a name followed by text on its line, where names stand on lines of their own: a stage direction?"
      )

  defp reason(:centred_plain),
    do: gettext("centred, with no name and no italics: a stage direction?")

  defp reason(:no_name_no_indent), do: gettext("no name and no indent: a stage direction?")

  defp reason(:aside_runs_on),
    do: gettext("goes on with the aside opened above: how far does it run?")

  defp reason({:pushed_overlong, count}),
    do:
      gettext(
        "starts to the right (%{count} spaces more), but with the verse before it is far over the measure: a whole verse?",
        count: count
      )

  defp reason({:pushed, count}),
    do:
      gettext("starts to the right (%{count} spaces more): it continues the verse before",
        count: count
      )

  defp reason({:pushed_a_little, count}),
    do:
      gettext(
        "starts a little to the right (%{count} spaces), but with the verse before it is over the measure: a whole verse?",
        count: count
      )

  defp reason(:fits_measure),
    do: gettext("with the verse before it makes the measure of one verse: does it continue it?")

  defp reason(:prose_indent), do: gettext("but the paragraph has prose's indent")
  defp reason(:long_paragraph), do: gettext("a long paragraph, of more than one line")

  defp reason(:indented_line),
    do: gettext("a line indented with spaces: the speech goes on in verse")

  defp reason(:run_indented),
    do: gettext("a short line, and the speech goes on in indented lines")

  defp reason({:short_run, count}),
    do: gettext("%{count} short lines running in the speech", count: count)

  defp reason(:lower_case_line),
    do: gettext("a line opens in lower case: a prose paragraph broken into lines")

  defp reason(:wrapped_prose),
    do: gettext("lines that open in lower case or break mid-sentence: prose broken into lines")

  defp reason(:long_lines_paused),
    do: gettext("long lines, each ending at a pause: prose or long verses?")

  defp reason(:nothing_to_continue), do: gettext("but there is no verse before to continue")

  defp reason(:next_starts_right),
    do: gettext("the next speech starts to the right: the verse goes on there")

  defp reason(:next_may_continue), do: gettext("the next speech may continue this verse")
  defp reason(:continued_in_turn), do: gettext("and the next speech continues it in turn")

  defp reason({:between, :v}),
    do: gettext("a short line; the speeches before and after are in verse")

  defp reason({:between, :pr}),
    do: gettext("a short line; the speeches before and after are in prose")

  defp reason(:between_verse_and_prose), do: gettext("a short line, between verse and prose")
  defp reason({:nearest, :v}), do: gettext("a short line; the nearest speech is in verse")
  defp reason({:nearest, :pr}), do: gettext("a short line; the nearest speech is in prose")

  defp reason(:nothing_around),
    do: gettext("a short line, with nothing around to decide between verse and prose")

  attr :piece, :map, required: true
  attr :open, :integer, default: nil
  attr :crowded, :boolean, required: true
  attr :review, :map, required: true

  defp piece(assigns) do
    assigns =
      assign(assigns,
        doubt: UnmarkedText.doubt?(assigns.piece),
        warning: PieceDraft.open_warning?(assigns.review, assigns.piece),
        error: Map.has_key?(assigns.review.errors, assigns.piece.id)
      )

    ~H"""
    <button
      type="button"
      id={"piece-#{@piece.id}"}
      phx-click="open"
      phx-value-id={@piece.id}
      data-line={@piece.line}
      data-doubt={@doubt}
      data-warning={@warning}
      data-error={@error}
      aria-expanded={to_string(@open == @piece.id)}
      class={[
        "block w-full cursor-pointer rounded-sm border-l-4 py-px pl-2 text-left",
        cond do
          @error -> "border-error bg-error/15"
          @warning -> "border-error bg-error/10"
          @doubt -> "border-warning bg-warning/10"
          @piece.reviewed -> "border-success"
          true -> "border-transparent"
        end,
        @open == @piece.id && "outline-2 outline-primary",
        piece_class(@piece.kind, @crowded)
      ]}
    >
      <span :if={@error} class="sr-only">{gettext("Error:")}</span>
      <span :if={@warning} class="sr-only">{gettext("Warning:")}</span>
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
      <span :if={@piece.source == :untagged} class="badge badge-sm badge-outline ml-1 font-sans">
        {gettext("no tag")}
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
  attr :warnings, :list, required: true
  attr :errors, :list, required: true
  attr :initial, :map, default: nil

  defp editor(assigns) do
    ~H"""
    <div
      id="text-editor"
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
      <p :for={kind <- @errors ++ @warnings} class="font-semibold text-error">{warning(kind)}</p>
      <p :if={@piece.source != :tag}>
        {gettext("Playcode proposes")}
        <strong>
          {kind_label(@piece.proposed_kind)}{if @piece.proposed_aside, do: " · #{gettext("aside")}"}
        </strong>: {Enum.map_join(
          @piece.reasons,
          "; ",
          &reason/1
        )}
        <span :if={not @piece.sure} class="font-semibold">{gettext("(the rules doubt it)")}</span>
      </p>
      <p :if={@initial} class="flex flex-wrap items-center gap-2">
        <button id="text-fix" type="button" phx-click="fix" class="btn btn-primary btn-xs">
          {gettext("Make “%{words}” the initial part", words: @initial.text)}
        </button>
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
        <button id="text-fine" type="button" phx-click="fine" class="btn btn-primary btn-xs">
          {gettext("It is fine")} <kbd class="kbd kbd-xs text-base-content">↵</kbd>
        </button>
        <label :if={UnmarkedText.spoken?(@piece.kind)} class="flex items-center gap-1">
          <input
            id="text-aside"
            type="checkbox"
            class="checkbox checkbox-xs"
            checked={@piece.aside}
            phx-click="aside"
          />
          {gettext("said aside")} <span class="font-mono">((…))</span>
        </label>
        <button id="text-close" type="button" phx-click="close" class="btn btn-ghost btn-xs">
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

  attr :piece, :map, required: true
  attr :open, :integer, required: true
  attr :crowded, :boolean, required: true
  attr :review, :map, required: true
  attr :runs, :any, required: true
  attr :initial, :any, required: true
  attr :pane, :atom, required: true

  defp row(assigns) do
    ~H"""
    <div id={"row-#{@piece.id}"} class="contents">
      <div class={[
        "min-w-0 lg:border-r lg:border-base-300 lg:pr-2",
        @pane != :review && "max-lg:hidden"
      ]}>
        <.piece piece={@piece} open={@open} crowded={@crowded} review={@review} />
      </div>
      <div
        data-reading
        class={["play-text min-w-0 pl-3 text-base", @pane == :review && "max-lg:hidden"]}
      >
        <.reading
          piece={@piece}
          number={@review.numbers[@piece.id]}
          lead={@review.leads[@piece.id]}
          unrecognised={:untagged in Map.get(@review.warnings, @piece.id, [])}
        />
      </div>
      <div :if={@runs} class="col-span-full">
        <.editor
          piece={@piece}
          runs={@runs}
          warnings={Map.get(@review.warnings, @piece.id, [])}
          errors={Map.get(@review.errors, @piece.id, [])}
          initial={@initial}
        />
      </div>
    </div>
    """
  end

  attr :piece, :map, required: true
  attr :number, :integer, default: nil
  attr :lead, :map, default: nil
  attr :unrecognised, :boolean, required: true

  defp reading(%{unrecognised: true} = assigns) do
    ~H"""
    <p class="font-sans text-xs italic text-base-content/70">
      {gettext("no tag: stored as unrecognised")}
    </p>
    """
  end

  defp reading(%{piece: %{front_matter: true}} = assigns) do
    ~H"""
    <p class="text-base-content/70"><.inline_content text={@piece.text} /></p>
    """
  end

  defp reading(%{piece: %{kind: kind}} = assigns) when kind in [:act, :scene] do
    ~H"""
    <p class={["text-center font-semibold", @piece.kind == :act && "mt-3", "mt-2"]}>
      <.inline_content text={@piece.text} />
    </p>
    """
  end

  defp reading(%{piece: %{kind: :speaker}} = assigns) do
    ~H"""
    <p class="speaker mt-2"><.inline_content text={@piece.text} /></p>
    """
  end

  defp reading(%{piece: %{kind: kind}} = assigns) when kind in [:stage, :mark] do
    ~H"""
    <p class="stage-direction pl-4"><.inline_content text={@piece.text} /></p>
    """
  end

  defp reading(%{piece: %{kind: :stanza}} = assigns), do: ~H""

  defp reading(assigns) do
    ~H"""
    <div class={["verse-line flex items-baseline gap-2", @piece.aside && "aside"]}>
      <span class={[
        "flex-1",
        @piece.kind == :vm && "part-m",
        @piece.kind == :vf && "part-f"
      ]}>
        <span :if={@lead} class={["ghost", @lead.indent && "pl-8"]} aria-hidden="true">
          <.inline_content text={@lead.lead} />
        </span>
        <.inline_content text={spoken_words(@piece)} />
      </span>
      <span class="line-number w-8 shrink-0 select-none text-left">{@number}</span>
    </div>
    """
  end

  defp spoken_words(piece) do
    {open, close} = InlineMarkup.aside_marker()
    Regex.replace(~r/\(\((.+?)\)\)/s, piece.text, "#{open}\\1#{close}")
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :front, Enum.filter(assigns.pieces, & &1.front_matter))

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
        phx-hook=".TextReview"
        data-play={@play.id}
        data-open={@open}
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
              {ngettext("1 reviewed", "%{count} reviewed", Enum.count(@pieces, & &1.reviewed))}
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
              title={speaker}
            >
              <span class="truncate">{speaker}</span>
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
          class="card border border-base-300 bg-base-100 p-3"
          aria-labelledby="text-rows-label"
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
              disabled={@doubts + @warnings == 0}
            >
              {gettext("Next (%{count})", count: @doubts + @warnings)}
              <kbd class="kbd kbd-xs text-base-content">N</kbd>
            </button>
            <span class="text-base-content/70">{gettext("A click on any piece opens it.")}</span>
          </div>
          <div
            id="text-panes"
            role="group"
            aria-label={gettext("Panes")}
            class="mb-1 flex flex-wrap items-center gap-1 text-sm"
          >
            <button
              :for={{pane, label} <- [review: gettext("Review"), reading: gettext("Reading view")]}
              type="button"
              phx-click="pane"
              phx-value-pane={pane}
              aria-pressed={to_string(@pane == pane)}
              class={[
                "btn btn-xs",
                @pane == pane && "btn-primary",
                pane == :review && "lg:hidden"
              ]}
            >
              {label}
            </button>
          </div>
          <div
            id="text-rows"
            tabindex="0"
            role="region"
            aria-labelledby="text-rows-label"
            class="h-[75vh] min-h-96 overflow-y-auto rounded border border-base-300 bg-base-200 py-2 pr-3 pl-2 font-serif"
          >
            <section
              :if={@front != []}
              id="text-front-matter"
              aria-labelledby="text-front-matter-label"
              class="mb-3 grid grid-cols-1 text-base-content/70 lg:grid-cols-2"
            >
              <h3
                id="text-front-matter-label"
                class="col-span-full font-sans text-xs uppercase tracking-wide"
              >
                {gettext("Front matter")}
              </h3>
              <.row
                :for={piece <- @front}
                piece={piece}
                pane={@pane}
                open={@open}
                crowded={MapSet.member?(@crowded, piece.line)}
                review={@review}
                runs={@open == piece.id && Enum.at(@paragraphs, piece.line).runs}
                initial={@open == piece.id && orphan_part_initial(@review, @pieces, piece)}
              />
            </section>
            <div class="grid grid-cols-1 lg:grid-cols-2">
              <.row
                :for={piece <- @pieces}
                :if={not piece.front_matter}
                piece={piece}
                pane={@pane}
                open={@open}
                crowded={MapSet.member?(@crowded, piece.line)}
                review={@review}
                runs={@open == piece.id && Enum.at(@paragraphs, piece.line).runs}
                initial={@open == piece.id && orphan_part_initial(@review, @pieces, piece)}
              />
            </div>
          </div>
        </section>
      </div>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".TextReview">
        export default {
          mounted() {
            const play = this.el.dataset.play
            this.key = `playcode.text.${play}`
            this.kept = this.stored(() => JSON.parse(localStorage.getItem(this.key)))
            if (this.kept) this.pushEvent("restore", this.kept)
            else this.restoreOld(play)
            this.handleEvent("text:keep", (kept) => this.keep(kept))
            this.handleEvent("text:clear", () => this.stored(() => localStorage.removeItem(this.key)))
            this.onKey = (event) => this.keydown(event)
            document.addEventListener("keydown", this.onKey)
            this.align()
          },
          align() {
            const rows = document.getElementById("text-rows")
            if (rows) window.EMOTHE.align(rows)
          },
          restoreOld(play) {
            const unmarked = this.stored(() => JSON.parse(localStorage.getItem(`playcode.unmarked.${play}`)))
            const premarked = this.stored(() => localStorage.getItem(`playcode.premarked.${play}`))
            if (unmarked) {
              this.keep({...unmarked, format: "unmarked"})
              this.pushEvent("restore", this.kept)
            } else if (premarked) {
              this.pushEvent("paste", {text: premarked})
            }
            this.stored(() => {
              localStorage.removeItem(`playcode.unmarked.${play}`)
              localStorage.removeItem(`playcode.premarked.${play}`)
            })
          },
          keep(kept) {
            this.kept = {...this.kept, ...kept}
            this.stored(() => localStorage.setItem(this.key, JSON.stringify(this.kept)))
          },
          updated() {
            if (this.el.dataset.open && this.el.dataset.open !== this.shown) {
              document.getElementById("text-editor")?.scrollIntoView({block: "nearest"})
            }
            this.shown = this.el.dataset.open
            this.align()
          },
          destroyed() { document.removeEventListener("keydown", this.onKey) },
          stored(use) { try { return use() } catch (_error) { return null } },
          keydown(event) {
            if (event.ctrlKey || event.metaKey || event.altKey) return
            if (event.target.closest("input, textarea, select")) return
            const click = (selector) => document.querySelector(selector)?.click()
            const open = this.el.dataset.open
            const key = event.key.toLowerCase()
            if (key === "n") click("#text-next")
            else if (open && key === "escape") click("#text-close")
            else if (open && key === "enter") click("#text-fine")
            else if (open && /^[0-9]$/.test(key)) {
              document.querySelectorAll("#text-editor [data-kind]")[(Number(key) + 9) % 10]?.click()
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
