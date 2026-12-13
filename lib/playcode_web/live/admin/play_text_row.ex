defmodule PlaycodeWeb.Admin.PlayTextRow do
  @moduledoc """
  One row of the Text from Word page (`PlayTextLive`): the bookmark, the piece, its
  reading view and, when it is open, the editor. The page streams the rows and sends one
  again only when what it shows changed; its events go to the page.
  """

  use PlaycodeWeb, :html

  import PlaycodeWeb.Components.PlayText, only: [inline_content: 1]

  alias Playcode.Import.Piece
  alias Playcode.PlayContent.{InlineMarkup, Stanzas}

  require Piece

  def kind_label(:speaker), do: gettext("speaker")
  def kind_label(:v), do: gettext("verse")
  def kind_label(:vi), do: gettext("initial part")
  def kind_label(:vm), do: gettext("middle part")
  def kind_label(:vf), do: gettext("final part")
  def kind_label(:pr), do: gettext("prose")
  def kind_label(:stage), do: gettext("stage direction")
  def kind_label(:mark), do: gettext("aside's mark")
  def kind_label(:scene), do: gettext("scene")
  def kind_label(:act), do: gettext("act")

  defp tag(kind), do: "{#{Piece.tag(kind)}}"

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

  defp warning(:unpaired_aside),
    do: gettext("(( or )) parted from its pair by a tag: the aside is not read")

  defp warning(:refused), do: gettext("Markup Playcode cannot store: correct it to import")

  defp warning(:closing_inside_act),
    do: gettext("Closing words with more of the act after them, stored as unrecognised")

  defp warning(:no_text), do: gettext("Nothing under a heading: there is no text to import")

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

  defp reason(:exit_after_stop),
    do: gettext("an exit after the end of a sentence, at the end of the line")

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

  defp reason({:off_measure, count, measure}),
    do:
      ngettext(
        "1 syllable; the verse around it has %{measure}",
        "%{count} syllables; the verse around it has %{measure}",
        count,
        measure: measure
      )

  defp reason({:split_off_measure, count, measure}),
    do:
      ngettext(
        "its verse's parts make 1 syllable; the verse around it has %{measure}",
        "its verse's parts make %{count} syllables; the verse around it has %{measure}",
        count,
        measure: measure
      )

  defp reason({:measure_in_prose, count, measure}),
    do:
      ngettext(
        "1 syllable, near the play's verse of %{measure}, opening with a capital as the line beside it does: verse within the prose?",
        "%{count} syllables, near the play's verse of %{measure}, opening with a capital as the line beside it does: verse within the prose?",
        count,
        measure: measure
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
  attr :open, :boolean, required: true
  attr :doubt, :boolean, required: true
  attr :warning, :boolean, required: true
  attr :error, :boolean, required: true

  attr :bookmark, :string, default: nil
  attr :closes_act, :boolean, default: false

  defp piece(assigns) do
    ~H"""
    <button
      type="button"
      id={"piece-#{@piece.id}"}
      phx-click={if @open, do: "close", else: "open"}
      phx-value-id={@piece.id}
      data-line={@piece.line}
      data-doubt={@doubt}
      data-warning={@warning}
      data-error={@error}
      aria-expanded={to_string(@open)}
      class={[
        "flex w-full cursor-pointer items-baseline gap-2 rounded-sm border-l-4 py-px pl-2 text-left",
        cond do
          @error -> "border-error bg-error/15"
          @warning -> "border-error bg-error/10"
          @doubt -> "border-warning bg-warning/10"
          @piece.reviewed -> "border-success"
          true -> "border-transparent"
        end,
        @open && "outline-2 outline-primary"
      ]}
    >
      <span :if={@error} class="sr-only">{gettext("Error:")}</span>
      <span :if={@warning} class="sr-only">{gettext("Warning:")}</span>
      <span :if={@doubt} class="sr-only">{gettext("Doubt:")}</span>
      <span
        :if={not @piece.front_matter}
        data-tag
        title={kind_label(@piece.kind)}
        class={[
          "w-10 shrink-0 rounded border text-center font-mono text-xs leading-5",
          tag_class(@piece.kind, @doubt)
        ]}
      >
        {if @doubt or @piece.source == :untagged, do: "?"}{Piece.tag(@piece.kind)}
      </span>
      <span
        :if={Piece.opens_stanza?(@piece)}
        data-stanza
        class={[
          "-ml-1 shrink-0 rounded border px-1 font-mono text-xs leading-5",
          if(@piece.stanza_type, do: "border-warning text-warning", else: "border-error text-error")
        ]}
      >
        <span aria-hidden="true">M</span><span class="sr-only">{gettext("opens a stanza")}</span>
        <span :if={@piece.stanza_type} class="font-sans">
          {Stanzas.name(@piece.stanza_type)}
        </span>
      </span>
      <span class={[
        "min-w-0",
        Piece.is_heading(@piece.kind) && "font-semibold",
        @piece.aside && "italic"
      ]}>
        <.inline_content text={@piece.text} />
        <span :if={@piece.aside} class="badge badge-sm badge-outline ml-1 not-italic">
          {gettext("aside")}
        </span>
        <span :if={@closes_act} class="badge badge-sm badge-outline ml-1 font-sans font-normal">
          {gettext("closes the act")}
        </span>
        <span :if={@piece.source == :untagged} class="badge badge-sm badge-outline ml-1 font-sans">
          {gettext("no tag")}
        </span>
        <span :if={@bookmark} class="sr-only">{gettext("Bookmarked:")}</span>
        <span :if={@bookmark} class="ml-2 font-sans text-xs not-italic text-primary">
          {@bookmark}
        </span>
      </span>
    </button>
    """
  end

  defp tag_class(_kind, true), do: "border-warning font-bold text-warning"
  defp tag_class(:speaker, _doubt), do: "border-primary text-primary"
  defp tag_class(kind, _doubt) when Piece.is_stage(kind), do: "border-info text-info"

  defp tag_class(kind, _doubt) when Piece.is_heading(kind),
    do: "border-base-content bg-base-content text-base-100"

  defp tag_class(kind, _doubt) when kind in [:vi, :vm, :vf], do: "border-success text-success"
  defp tag_class(_kind, _doubt), do: "border-base-300 text-base-content/70"

  attr :piece, :map, required: true
  attr :runs, :list, required: true
  attr :warnings, :list, required: true
  attr :errors, :list, required: true
  attr :initial, :map, default: nil
  attr :bookmark, :string, default: nil
  attr :noting, :boolean, default: false

  defp editor(assigns) do
    {kinds, more} = Enum.split(Enum.zip(Piece.kinds(), ~w(1 2 3 4 5 6 7 8 9 0)), 7)

    more_shown? =
      Enum.any?([assigns.piece.kind, assigns.piece.proposed_kind], &(&1 in [:mark, :scene, :act]))

    assigns = assign(assigns, kinds: kinds, more: more, more_shown?: more_shown?)

    ~H"""
    <div
      id="text-editor"
      phx-hook="TextEditor"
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
          {gettext("Make “%{words}” the initial part", words: InlineMarkup.plain(@initial.text))}
        </button>
      </p>
      <div class="flex flex-wrap gap-1" role="group" aria-label={gettext("Kind")}>
        <.kind :for={{kind, key} <- @kinds} kind={kind} key={key} chosen={@piece.kind} />
        <span id="text-more" hidden={not @more_shown?} class="contents">
          <.kind :for={{kind, key} <- @more} kind={kind} key={key} chosen={@piece.kind} />
        </span>
        <button
          :if={not @more_shown?}
          type="button"
          phx-click={JS.remove_attribute("hidden", to: "#text-more") |> JS.hide()}
          class="btn btn-ghost btn-xs gap-1 border-dashed border-base-300"
        >
          {gettext("more…")}
          <kbd :for={{_kind, key} <- @more} class="kbd kbd-xs text-base-content">{key}</kbd>
        </button>
      </div>
      <div class="flex flex-wrap items-center gap-3">
        <button id="text-fine" type="button" phx-click="fine" class="btn btn-primary btn-xs">
          {gettext("It is fine")} <kbd class="kbd kbd-xs text-base-content">↵</kbd>
        </button>
        <label :if={Piece.is_spoken(@piece.kind)} class="flex items-center gap-1">
          <input
            id="text-aside"
            type="checkbox"
            class="checkbox checkbox-xs"
            checked={@piece.aside}
            phx-click="aside"
          />
          {gettext("said aside")} <span class="font-mono">((…))</span>
        </label>
        <label :if={Piece.is_verse(@piece.kind)} class="flex items-center gap-1">
          <input
            id="text-stanza"
            type="checkbox"
            class="checkbox checkbox-xs"
            checked={@piece.stanza}
            phx-click="stanza"
          />
          {gettext("opens a stanza")} <span class="font-mono">{"{M}"}</span>
          <kbd class="kbd kbd-xs text-base-content">E</kbd>
        </label>
        <form
          :if={Piece.opens_stanza?(@piece)}
          id="text-stanza-type"
          phx-change="stanza_type"
          class="flex items-center gap-1"
        >
          <label for="text-stanza-type-select">{gettext("Stanza")}</label>
          <select
            id="text-stanza-type-select"
            name="stanza_type"
            class="select select-xs w-40"
          >
            {Phoenix.HTML.Form.options_for_select(
              [{gettext("none yet"), ""} | Stanzas.options()],
              @piece.stanza_type || ""
            )}
          </select>
          <button
            id="text-fill"
            type="button"
            phx-click="fill_stanza"
            disabled={@piece.stanza_type == nil}
            class="btn btn-ghost btn-xs border-base-300"
          >
            {gettext("Give it to the next {M}, up to one with a type")}
            <kbd class="kbd kbd-xs text-base-content">A</kbd>
          </button>
        </form>
        <form
          :if={@noting}
          id="text-bookmark-note"
          phx-submit="keep_bookmark"
          class="flex items-center gap-1"
        >
          <input
            type="text"
            name="note"
            maxlength="200"
            aria-label={gettext("Why come back to it (optional)")}
            placeholder={gettext("Why come back to it (optional)")}
            phx-mounted={JS.focus()}
            phx-keydown="cancel_note"
            phx-key="Escape"
            class="input input-xs w-64"
          />
          <button type="submit" class="btn btn-primary btn-outline btn-xs">
            ★ {gettext("Keep")} <kbd class="kbd kbd-xs text-base-content">↵</kbd>
          </button>
        </form>
        <button
          :if={not @noting}
          id="text-bookmark"
          type="button"
          phx-click="bookmark"
          phx-value-id={@piece.id}
          aria-pressed={to_string(@bookmark != nil)}
          class="btn btn-ghost btn-xs border-base-300"
        >
          {if @bookmark,
            do: "★ " <> gettext("Remove bookmark"),
            else: "☆ " <> gettext("To come back to")}
          <kbd class="kbd kbd-xs text-base-content">M</kbd>
        </button>
        <button id="text-close" type="button" phx-click="close" class="btn btn-ghost btn-xs">
          {gettext("Close")} <kbd class="kbd kbd-xs text-base-content">Esc</kbd>
        </button>
      </div>
    </div>
    """
  end

  attr :kind, :atom, required: true
  attr :key, :string, required: true
  attr :chosen, :atom, required: true

  defp kind(assigns) do
    ~H"""
    <button
      type="button"
      data-kind={@kind}
      phx-click="choose"
      phx-value-kind={@kind}
      aria-pressed={to_string(@chosen == @kind)}
      class={[
        "btn btn-xs gap-1",
        if(@chosen == @kind, do: "btn-primary", else: "btn-ghost border-base-300")
      ]}
    >
      <kbd class="kbd kbd-xs text-base-content">{@key}</kbd>
      {kind_label(@kind)}
      <span class="font-mono">{tag(@kind)}</span>
    </button>
    """
  end

  defp typed_parts(runs) do
    for run <- runs, {part, i} <- Enum.with_index(String.split(run.text, "\t")) do
      {i > 0, part, run.italic}
    end
  end

  attr :piece, :map, required: true
  attr :pane, :atom, required: true
  attr :bookmark, :string, default: nil, doc: "why the line is bookmarked; nil when it is not"
  attr :doubt, :boolean, required: true
  attr :original, :map, default: nil
  attr :warning, :boolean, required: true
  attr :warnings, :list, required: true
  attr :errors, :list, required: true
  attr :number, :integer, default: nil
  attr :lead, :map, default: nil
  attr :open, :map, default: nil, doc: "the editor's runs and initial, when the row is open"
  attr :changed, :integer, default: nil, doc: "the review that last changed the row"
  attr :closes_act, :boolean, default: false

  def row(assigns) do
    ~H"""
    <%!-- A grid per row, skipped off screen: in one grid of the whole play (5,000 cells for
    The Jew of Malta) every change the page made cost 200 ms of layout. --%>
    <div
      id={"row-#{@piece.id}"}
      data-bookmark={@bookmark != nil}
      class="grid grid-cols-[1.5rem_minmax(0,1fr)] [contain-intrinsic-size:auto_1.75rem] [content-visibility:auto] lg:grid-cols-[1.5rem_minmax(0,1fr)_minmax(0,1fr)]"
    >
      <span aria-hidden="true" class="self-start pt-0.5 text-center font-sans text-sm text-primary">
        {if @bookmark, do: "★"}
      </span>
      <div
        data-changed={@changed}
        class={[
          "min-w-0 lg:border-r lg:border-base-300 lg:pr-2",
          @pane != :review && "max-lg:hidden",
          changed_class(@changed)
        ]}
      >
        <.piece
          piece={@piece}
          bookmark={@bookmark}
          open={@open != nil}
          doubt={@doubt}
          warning={@warning}
          error={@errors != []}
          closes_act={@closes_act}
        />
      </div>
      <div
        :if={@pane == :original}
        data-original
        class="min-w-0 pl-3 font-serif text-base"
      >
        <.original :if={@original} item={@original} />
      </div>
      <div
        :if={@pane != :original}
        data-reading
        data-changed={@changed}
        class={[
          "play-text min-w-0 pl-3 text-base",
          @pane == :review && "max-lg:hidden",
          changed_class(@changed)
        ]}
      >
        <.reading
          piece={@piece}
          number={@number}
          lead={@lead}
          unrecognised={:untagged in @warnings}
        />
      </div>
      <div :if={@open} class="col-span-full">
        <.editor
          piece={@piece}
          runs={@open.runs}
          warnings={@warnings}
          errors={@errors}
          initial={@open.initial}
          bookmark={@bookmark}
          noting={@open.noting}
        />
      </div>
    </div>
    """
  end

  # Two names for one animation: a row changed twice in a row changes class, so it flashes again.
  defp changed_class(nil), do: nil
  defp changed_class(review), do: "row-changed-#{rem(review, 2)}"

  attr :item, :map, required: true

  defp original(assigns) do
    ~H"""
    <span class={[
      @item.kind == :stage && "italic text-base-content/80",
      @item.kind == :speaker && "font-sans text-xs font-semibold uppercase tracking-wide"
    ]}>
      {@item.text}
    </span>
    <span :if={@item.lines > 1} class="font-sans text-xs text-base-content/70">
      {gettext("(%{count} lines)", count: @item.lines)}
    </span>
    <span :if={@item.hint?} data-hint class="badge badge-warning badge-sm font-sans">
      {original_kind(@item.kind)}
    </span>
    """
  end

  defp original_kind(:speaker), do: kind_label(:speaker)
  defp original_kind(:stage), do: kind_label(:stage)
  defp original_kind(:speech), do: gettext("speech")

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

  defp reading(%{piece: %{kind: kind}} = assigns) when Piece.is_heading(kind) do
    ~H"""
    <p class={["text-center font-semibold", if(@piece.kind == :act, do: "mt-3", else: "mt-2")]}>
      <.inline_content text={@piece.text} />
    </p>
    """
  end

  defp reading(%{piece: %{kind: :speaker}} = assigns) do
    ~H"""
    <p data-speaker class="speaker mt-2"><.inline_content text={@piece.text} /></p>
    """
  end

  defp reading(%{piece: %{kind: kind}} = assigns) when Piece.is_stage(kind) do
    ~H"""
    <p class="stage-direction pl-4"><.inline_content text={@piece.text} /></p>
    """
  end

  defp reading(assigns) do
    ~H"""
    <div class={["verse-line flex items-baseline gap-2", @piece.aside && "aside"]}>
      <span
        id={@lead && "lead-#{@piece.id}"}
        phx-hook={@lead && "AlignParts"}
        class={[
          "flex-1",
          @piece.kind == :vm && "part-m",
          @piece.kind == :vf && "part-f",
          (Piece.opens_stanza?(@piece) and @piece.kind in [:v, :vi]) && "pl-8"
        ]}
      >
        <span :if={@lead} data-lead class={["ghost", @lead.indent && "pl-8"]} aria-hidden="true">
          <.inline_content text={@lead.lead} />
        </span>
        <.inline_content text={spoken_words(@piece)} />
      </span>
      <span data-number class="line-number w-8 shrink-0 select-none text-left">{@number}</span>
    </div>
    """
  end

  defp spoken_words(piece) do
    {open, close} = InlineMarkup.aside_marker()
    Regex.replace(~r/\(\((.+?)\)\)/s, piece.text, "#{open}\\1#{close}")
  end
end
