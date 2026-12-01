defmodule PlaycodeWeb.Admin.PlayFormLive do
  @moduledoc """
  /admin/plays/new and /admin/plays/:id/edit: a play's metadata, including the curated
  research fields a TEI re-import never overwrites.
  """

  use PlaycodeWeb, :live_view

  alias Playcode.Authz
  alias Playcode.Catalogue
  alias Playcode.Catalogue.Play
  alias Playcode.PlayContent
  alias Playcode.PlayContent.Numbering
  alias PlaycodeWeb.Admin.LiveHelpers
  alias PlaycodeWeb.PlayLabels

  @al_project_description "El proyecto Artelope supone la creación de un banco de datos, argumentos y ediciones para un corpus fundamental del patrimonio literario español: el teatro de Lope de Vega y, extendido, en los últimos años, a Guillén de Castro."

  # FileMaker's blurb, with Playcode credited where FileMaker credited its programmer.
  @emothe_project_description Enum.join(
                                [
                                  "La Biblioteca Digital EMOTHE (antes denominada Colección de Textos Clásicos Europeos (CTCE)) supone la creación de una base de datos de teatro clásico europeo en diferentes idiomas, versiones y refundiciones, todas ellas hipervinculadas.",
                                  "Bogdan Mircea es responsable del desarrollo de Playcode, la plataforma que genera los archivos XML-TEI de las obras, sus estadísticas, su edición web y la visualización en paralelo de originales y traducciones."
                                ],
                                "\n\n"
                              )

  # The projects that funded the corpus, as FileMaker lists them, with the current one
  # (missing from FileMaker) first.
  @funder Enum.join(
            [
              ~s[Ministerio de Ciencia e Innovación – Agencia Estatal de Investigación -FEDER/ERDF: "EMOTHE: Segunda fase del teatro español y europeo de los siglos XVI y XVII: patrimonio y bases de datos (ASODAT Tercera Fase)" ref. PID2022-136431NB-C65 (2023-09-01 / 2027-08-31)],
              ~s["Teatro español y europeo de los siglos XVI y XVII: patrimonio y bases de datos" (EMOTHE) ref. PID2019-104045GB-C54 (2020-06-01 / 2023-05-31)],
              ~s[Ministerio de Ciencia, Innovación y Universidades, Ministerio de Economía y Competitividad – Agencia Estatal de Investigación -FEDER/ERDF: "Teatro europeo de los siglos XVI y XVII: patrimonio y bases de datos" (EMOTHE) ref. FFI2016-80314-P (2016-12-30 /2019-12-31)],
              ~s[Programa Estatal Redes de Excelencia, "Red del Patrimonio Teatral Clásico Español", ref. FFI2015-71441-REDC (2015-12-01 / 2017-11-30)],
              ~s[Ministerio de Ciencia e Innovación, "Base de datos, argumentos y textos del teatro clásico español", ref. FFI2012-34347 (2013-02-01 / 2016-12-31)],
              ~s[Ministerio de Ciencia e Innovación, "Patrimonio teatral clásico español: textos e instrumentos de investigación", ref. CSD 2009-00033 (2009-12-17 / 2014-12-13)],
              ~s[Ministerio de Ciencia e Innovación, "ARTELOPE. Base de datos, argumentos y textos del teatro clásico español", ref. FFI2009-12730 (2010-01-01 / 2012-12-31)]
            ],
            "; "
          )

  # The rest of the header FileMaker writes into a new file today, ARTELOPE's too. The
  # sponsor, authority and place are every file's; the funder and publisher are the newest
  # of the corpus's three (203 older files, the 19 ARTELOPE ones among them, name the
  # Dirección General de Investigación and "Proyecto ARTELOPE").
  @header_defaults %{
    "editorial_declaration" =>
      "Las presentes ediciones digitales están basadas, en su mayor parte, en ediciones científicas de reconocido prestigio y se ha tratado, en la mayoría de ocasiones, de respetar sus criterios de edición. Solo en casos muy puntuales el editor digital ha introducido leves cambios de los que da cumplida cuenta en el apartado de \u201cNotas\u201d.",
    "sponsor" =>
      "Plan Nacional de Investigación Científica, Desarrollo e Innovación Tecnológica (Plan Nacional de I+D+i)",
    "funder" => @funder,
    "publisher" => "ARTELOPE/EMOTHE Universitat de València",
    "authority" => "Universitat de València - Estudi General. http://www.uv.es",
    "availability_note" =>
      "La Biblioteca Digital EMOTHE: The Classics of Early Modern European Theatre pertenece al proyecto EMOTHE del grupo de investigación ARTELOPE y ofrece en la web textos completos en acceso abierto, según la licencia que se indique. Se ruega citar la procedencia: \"Oleza, Joan et al. EMOTHE: The Classics of Early Modern European Theatre. Valencia: ARTELOPE/EMOTHE Universitat de València, 2010-. https://emothe.uv.es/biblioteca/\"",
    "pub_place" => "Valencia"
  }

  # The acknowledgement the funding agency asks of every edition, worded by the team in
  # each language; a play in a language not here starts without one.
  @funding_notes %{
    "es" =>
      {"Nota a esta edición digital",
       "Esta publicación es parte del proyecto I+D+i «EMOTHE: Second Phase of Early Modern Spanish and European Theatre: heritage and databases (ASODAT Third Phase)», referencia PID2022-136431NB-C65, financiado por MICIN/AEI/10.13039/501100011033 y por FEDER Una manera de hacer Europa."},
    "en" =>
      {"Note on this digital edition",
       "This publication is part of the research project «EMOTHE: Second Phase of Early Modern Spanish and European Theatre: heritage and databases (ASODAT Third Phase)», reference PID2022-136431NB-C65, funded by MICIN/AEI/10.13039/501100011033 and by the European Regional Development Fund (ERDF)."},
    "fr" =>
      {"Note sur cette édition numérique",
       "Cette publication fait partie du projet I+D+i «EMOTHE: Second Phase of Early Modern Spanish and European Theatre: heritage and databases (ASODAT Third Phase)», référence PID2022-136431NB-C65 financé par MICIN/AEI/10.13039/501100011033 et FEDER/ERDF."},
    "it" =>
      {"Nota a questa edizione digitale",
       "Questa pubblicazione fa parte del progetto di ricerca I+D+i «EMOTHE: Second Phase of Early Modern Spanish and European Theatre: heritage and databases (ASODAT Third Phase)», riferimento PID2022-136431NB-C65, finanziato dal MICIN/AEI/10.13039/501100011033 e dal FESR/ERDF."},
    "pt" =>
      {"Nota sobre esta edição digital",
       "Esta publicação faz parte do projeto de investigação I+D+i «EMOTHE: Second Phase of Early Modern Spanish and European Theatre: heritage and databases (ASODAT Third Phase)», referência PID2022-136431NB-C65, financiado pelo MICIN/AEI/10.13039/501100011033 e pelo FEDER/ERDF."}
  }

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       numbering_changes: nil,
       can_change_code: Authz.can?(socket.assigns.current_user, :change_play_code)
     )}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, _params) do
    play = %Play{}

    initial_params =
      %{"library" => "EMOTHE", "number" => next_number("EMOTHE")}
      |> maybe_apply_corpus_defaults()

    socket
    |> assign(:page_title, gettext("New Play"))
    |> assign(:play, play)
    |> assign(:slug_typed, false)
    |> assign(:form, to_form(Catalogue.change_play_form(play, initial_params)))
    |> assign(:parent_play_id, nil)
    |> assign(:parent_play_label, "")
    |> assign(:parent_play_search, "")
    |> assign(:parent_play_suggestions, [])
    |> assign(:attribution_mode, :select)
    |> assign(:variant_count, 0)
    |> assign(:play_context, nil)
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    play = Catalogue.get_play!(id)
    apply_edit_action(socket, play)
  end

  defp apply_edit_action(socket, play) do
    parent_label =
      if play.parent_play_id do
        parent = Catalogue.get_play!(play.parent_play_id)
        "#{parent.title} (#{parent.code})"
      else
        ""
      end

    attribution_mode =
      if play.author_attribution && !known_attribution?(play.author_attribution),
        do: :custom,
        else: :select

    socket
    |> assign(:page_title, "#{gettext("Edit")}: #{play.title}")
    |> assign(:play, play)
    |> assign(:form, to_form(Catalogue.change_play_form(play)))
    |> assign(:parent_play_id, play.parent_play_id)
    |> assign(:parent_play_label, parent_label)
    |> assign(:parent_play_search, "")
    |> assign(:parent_play_suggestions, [])
    |> assign(:attribution_mode, attribution_mode)
    |> assign(:variant_count, PlayContent.count_variants(play.id))
    |> assign(:play_context, %{play: play, active_tab: :metadata})
  end

  @impl true
  def handle_event("validate", %{"play" => play_params} = params, socket) do
    # A new play's header texts follow its library, filling what is blank; one the
    # researcher empties stays empty.
    play_params =
      if socket.assigns.live_action == :new and params["_target"] == ["play", "library"],
        do:
          play_params
          |> Map.put("number", next_number(play_params["library"]))
          |> maybe_apply_corpus_defaults(),
        else: play_params

    {play_params, socket} = name_from_title(play_params, params["_target"], socket)
    play_params = keep_code(play_params, socket)

    {play_params, socket} =
      if play_params["author_attribution"] == "__other__" do
        {Map.put(play_params, "author_attribution", ""),
         assign(socket, :attribution_mode, :custom)}
      else
        {play_params, socket}
      end

    changeset = Catalogue.change_play_form(socket.assigns.play, play_params)

    # A count of the numbers a save would change was for the form as submitted; the next
    # submit counts again.
    {:noreply,
     assign(socket,
       form: to_form(Map.put(changeset, :action, :validate)),
       numbering_changes: nil
     )}
  end

  def handle_event("save", %{"play" => play_params}, socket) do
    play_params =
      play_params
      |> LiveHelpers.drop_blank_rows("revisions", ~w(date people description note))
      |> keep_code(socket)

    save_play(socket, socket.assigns.live_action, play_params)
  end

  def handle_event("suggest_parent", params, socket) do
    search = params["parent_play_search"] || ""

    suggestions =
      if String.trim(search) == "" do
        []
      else
        Catalogue.list_plays(
          search: search,
          hide_test: not Authz.can?(socket.assigns.current_user, :see_test_plays)
        )
        |> Enum.reject(&(&1.id == socket.assigns.play.id))
        |> Enum.take(8)
      end

    {:noreply, assign(socket, parent_play_search: search, parent_play_suggestions: suggestions)}
  end

  def handle_event("pick_parent", %{"id" => id, "label" => label}, socket) do
    {:noreply,
     socket
     |> assign(:parent_play_id, id)
     |> assign(:parent_play_label, label)
     |> assign(:parent_play_search, "")
     |> assign(:parent_play_suggestions, [])}
  end

  def handle_event("clear_parent", _, socket) do
    {:noreply,
     socket
     |> assign(:parent_play_id, nil)
     |> assign(:parent_play_label, "")
     |> assign(:parent_play_search, "")
     |> assign(:parent_play_suggestions, [])}
  end

  def handle_event("copy_field", %{"source" => source, "target" => target}, socket) do
    form = socket.assigns.form
    value = Phoenix.HTML.Form.input_value(form, String.to_existing_atom(source)) || ""

    # The form's last params, as typed, with the copied value: a field never typed in comes
    # from the play.
    changeset =
      Catalogue.change_play_form(socket.assigns.play, Map.put(form.params, target, value))

    {:noreply, assign(socket, form: to_form(Map.put(changeset, :action, :validate)))}
  end

  def handle_event("set_attribution_mode", %{"mode" => "custom"}, socket) do
    {:noreply, assign(socket, :attribution_mode, :custom)}
  end

  def handle_event("set_attribution_mode", %{"mode" => "select"}, socket) do
    {:noreply, assign(socket, :attribution_mode, :select)}
  end

  defp code_editing(%{can_change_code: true, play: %{is_complete: true}}), do: :none
  defp code_editing(%{can_change_code: true}), do: :all
  defp code_editing(%{live_action: :new}), do: :slug
  defp code_editing(_assigns), do: :none

  # The fields the form leaves out are the page's; the browser can still send any.
  defp keep_code(params, socket) do
    params = Map.delete(params, "code")

    case code_editing(socket.assigns) do
      :all ->
        params

      :slug ->
        Map.merge(params, %{"library" => "EMOTHE", "number" => next_number("EMOTHE")})

      :none ->
        %{library: library, number: number, slug: slug} = socket.assigns.play
        Map.merge(params, %{"library" => library, "number" => to_string(number), "slug" => slug})
    end
  end

  # A title comes with a name generated keys earlier: only the name's own field owns it.
  defp name_from_title(params, ["play", "slug"], %{assigns: %{live_action: :new}} = socket),
    do: {params, assign(socket, :slug_typed, params["slug"] not in [nil, ""])}

  defp name_from_title(
         params,
         _target,
         %{assigns: %{live_action: :new, slug_typed: false}} = socket
       ),
       do: {Map.put(params, "slug", Play.slug_from_title(params["title"])), socket}

  defp name_from_title(params, _target, socket), do: {params, socket}

  defp next_number(library), do: Play.padded_number(%{number: Catalogue.next_number(library)})

  defp number_value(%{value: number}) when is_integer(number),
    do: Play.padded_number(%{number: number})

  defp number_value(%{value: number}), do: number

  defp library_options,
    do: [{"EMOTHE", "EMOTHE"}, {"ARTELOPE (AL)", "AL"}, {gettext("TEST (trials)"), "TEST"}]

  @attribution_options ~w(fiable dudosa atribuida anónima apócrifa)

  defp known_attribution?(value) do
    value in @attribution_options
  end

  defp attribution_options do
    [
      {"—", ""},
      {gettext("Fiable (reliable)"), "fiable"},
      {gettext("Dudosa (doubtful)"), "dudosa"},
      {gettext("Atribuida (attributed)"), "atribuida"},
      {gettext("Anónima (anonymous)"), "anónima"},
      {gettext("Apócrifa (apocryphal)"), "apócrifa"},
      {gettext("Other..."), "__other__"}
    ]
  end

  defp maybe_apply_corpus_defaults(params) do
    corpus_project =
      case params["library"] do
        "AL" -> @al_project_description
        "EMOTHE" -> @emothe_project_description
        _other -> nil
      end

    if corpus_project do
      @header_defaults
      |> Map.put("project_description", corpus_project)
      |> Enum.reduce(params, fn {key, value}, params -> fill_if_blank(params, key, value) end)
    else
      params
    end
  end

  defp fill_if_blank(params, key, value) do
    if String.trim(params[key] || "") == "",
      do: Map.put(params, key, value),
      else: params
  end

  defp save_play(socket, :new, play_params) do
    case Catalogue.create_play_from_form(play_params) do
      {:ok, play} ->
        add_funding_note(play)

        LiveHelpers.log_activity(socket, "create", "play", play.id, %{
          title: play.title,
          code: play.code
        })

        {:noreply,
         socket
         |> put_flash(:info, gettext("Play created successfully."))
         |> push_navigate(to: ~p"/admin/plays/#{play.id}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  # A save that would move numbers (Manual switched off, or the type or restart changed on a
  # play that is not Manual) says how many first, and goes through on the second submit,
  # which carries that count back (numbering spec, "The admin").
  defp save_play(socket, :edit, play_params) do
    old = socket.assigns.play
    rule = numbering_rule(Catalogue.change_play_form(old, play_params))

    changes =
      if rule.numbering_manual or rule == numbering_rule(old),
        do: 0,
        else: Numbering.changes(old, rule)

    if changes > 0 and play_params["confirm_numbering"] != to_string(changes) do
      changeset = Catalogue.change_play_form(old, play_params)
      {:noreply, assign(socket, form: to_form(changeset), numbering_changes: changes)}
    else
      update_play(socket, play_params, rule != numbering_rule(old))
    end
  end

  defp numbering_rule(%Ecto.Changeset{} = changeset),
    do: changeset |> Ecto.Changeset.apply_changes() |> numbering_rule()

  defp numbering_rule(play),
    do: Map.take(play, [:numbering_type, :numbering_restart, :numbering_manual])

  defp update_play(socket, play_params, renumber?) do
    case Catalogue.update_play_from_form(socket.assigns.play, play_params) do
      {:ok, play} ->
        if renumber?, do: PlayContent.refresh_derived(play.id)

        LiveHelpers.log_activity(socket, "update", "play", play.id, %{
          title: play.title,
          code: play.code
        })

        {:noreply,
         socket
         |> put_flash(:info, gettext("Play updated successfully."))
         |> push_navigate(to: ~p"/admin/plays/#{play.id}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  defp add_funding_note(play) do
    with {heading, content} <- @funding_notes[play.language] do
      {:ok, _} =
        Catalogue.create_paratext(%{
          play_id: play.id,
          kind: "nota_edicion_digital",
          heading: heading,
          content: content
        })
    end
  end

  defp language_options do
    [
      {gettext("Spanish"), "es"},
      {gettext("English"), "en"},
      {gettext("Italian"), "it"},
      {gettext("Catalan"), "ca"},
      {gettext("French"), "fr"},
      {gettext("Portuguese"), "pt"}
    ]
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.page width={:form}>
      <.page_header>
        {if @play_context, do: gettext("Metadata"), else: @page_title}
        <:subtitle>
          {gettext("Update bibliographic and editorial metadata for this play.")}
        </:subtitle>
      </.page_header>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".DirtyForm">
        export default {
          mounted() {
            // The server says whether there are unsaved changes; a submit clears them.
            this.dirty = () => this.el.dataset.dirty === "true" && !this.submitting
            this.el.addEventListener("submit", () => { this.submitting = true })

            this.navHandler = (e) => {
              if (!this.dirty()) return
              const link = e.target.closest("a[data-phx-link]")
              if (!link) return
              if (!window.confirm(this.el.dataset.discard)) {
                e.preventDefault()
                e.stopPropagation()
              }
            }
            document.addEventListener("click", this.navHandler, true)

            this.beforeUnload = (e) => {
              if (this.dirty()) { e.preventDefault(); e.returnValue = "" }
            }
            window.addEventListener("beforeunload", this.beforeUnload)
          },
          // A save the server refused leaves the changes unsaved.
          updated() { this.submitting = false },
          destroyed() {
            document.removeEventListener("click", this.navHandler, true)
            window.removeEventListener("beforeunload", this.beforeUnload)
          }
        }
      </script>

      <nav
        aria-label={gettext("Form sections")}
        class="mb-4 flex flex-wrap gap-x-4 gap-y-1 text-sm"
      >
        <a
          :for={{id, name} <- sections(@live_action)}
          href={"#" <> id}
          class="link link-hover text-primary"
        >
          {name}
        </a>
      </nav>

      <.form
        for={@form}
        id="play-form"
        phx-change="validate"
        phx-submit="save"
        phx-hook=".DirtyForm"
        data-discard={gettext("You have unsaved changes. Discard them?")}
        data-dirty={to_string(dirty?(@live_action, @form, @parent_play_id, @play))}
      >
        <.card id="form-titles" title={gettext("Titles and code")}>
          <div class="space-y-4">
            <div class="grid grid-cols-1 gap-4 md:grid-cols-2">
              <div>
                <label class="label" for={@form[:title].id}>
                  <span class="label-text font-medium">{gettext("Title")} *</span>
                </label>
                <.input field={@form[:title]} type="text" required />
              </div>
              <div>
                <label class="label" for={@form[:original_title].id}>
                  <span class="label-text font-medium">
                    {gettext("Original Title")}
                    <button
                      type="button"
                      phx-click="copy_field"
                      phx-value-source="title"
                      phx-value-target="original_title"
                      class="btn btn-ghost btn-xs ml-1 font-normal"
                    >
                      <.icon name="hero-clipboard-document-mini" class="size-3.5" />
                      {gettext("Copy from Title")}
                    </button>
                  </span>
                </label>
                <.input
                  field={@form[:original_title]}
                  type="text"
                  placeholder={gettext("Title in original language")}
                />
              </div>
            </div>

            <div class="grid grid-cols-1 gap-4 md:grid-cols-2">
              <div>
                <label class="label" for={@form[:title_sort].id}>
                  <span class="label-text font-medium">
                    {gettext("Title (sort)")}
                    <button
                      type="button"
                      phx-click="copy_field"
                      phx-value-source="title"
                      phx-value-target="title_sort"
                      class="btn btn-ghost btn-xs ml-1 font-normal"
                    >
                      <.icon name="hero-clipboard-document-mini" class="size-3.5" />
                      {gettext("Copy from Title")}
                    </button>
                  </span>
                </label>
                <.input
                  field={@form[:title_sort]}
                  type="text"
                  placeholder={gettext("Alphabetical sorting form")}
                />
              </div>
              <div>
                <label class="label" for={@form[:edition_title].id}>
                  <span class="label-text font-medium">
                    {gettext("Edition Title")}
                    <button
                      type="button"
                      phx-click="copy_field"
                      phx-value-source="title"
                      phx-value-target="edition_title"
                      class="btn btn-ghost btn-xs ml-1 font-normal"
                    >
                      <.icon name="hero-clipboard-document-mini" class="size-3.5" />
                      {gettext("Copy from Title")}
                    </button>
                  </span>
                </label>
                <.input
                  field={@form[:edition_title]}
                  type="text"
                  placeholder={gettext("Full editorial citation")}
                />
              </div>
            </div>

            <div id="code-card" class="space-y-3 rounded-box border border-base-300 bg-base-200 p-4">
              <div class="flex flex-wrap items-center gap-3">
                <span class="font-medium">{gettext("Code")}</span>
                <.icon
                  :if={code_editing(assigns) == :none}
                  name="hero-lock-closed-mini"
                  class="size-4"
                />
                <span id="play-code" class="font-mono text-xl">{@form[:code].value}</span>
                <span :if={code_editing(assigns) == :slug} class="text-xs text-base-content/70">
                  {gettext("EMOTHE, the next number")}
                </span>
              </div>
              <.error :for={msg <- Enum.map(@form[:code].errors, &translate_error/1)}>
                {msg}
              </.error>
              <div
                :if={code_editing(assigns) == :all}
                class="grid grid-cols-1 gap-3 md:grid-cols-[10rem_8rem_minmax(0,1fr)]"
              >
                <.input
                  field={@form[:library]}
                  type="select"
                  label={gettext("Library")}
                  options={library_options()}
                />
                <.input
                  field={@form[:number]}
                  type="text"
                  label={gettext("Number")}
                  value={number_value(@form[:number])}
                  class="w-full input font-mono"
                />
                <.input
                  field={@form[:slug]}
                  type="text"
                  label={gettext("File name (from the title)")}
                  class="w-full input font-mono"
                />
              </div>
              <div :if={code_editing(assigns) == :slug} class="max-w-md">
                <.input
                  field={@form[:slug]}
                  type="text"
                  label={gettext("File name (from the title)")}
                  class="w-full input font-mono"
                />
              </div>
              <p :if={code_editing(assigns) == :none} class="text-sm text-base-content/70">
                {if @play.is_complete,
                  do: gettext("A published play keeps its code: it is its address on the site."),
                  else: gettext("Only an admin changes the code.")}
              </p>
            </div>
          </div>
        </.card>

        <.card id="form-relationship" title={gettext("Work Relationship")}>
          <div class="space-y-3">
            <div class="grid grid-cols-1 gap-4 md:grid-cols-2">
              <div>
                <label class="label" for={@form[:relationship_type].id}>
                  <span class="label-text font-medium">{gettext("Relationship Type")}</span>
                </label>
                <.input
                  field={@form[:relationship_type]}
                  type="select"
                  options={PlayLabels.relationship_type_options()}
                />
              </div>
              <div>
                <label class="label">
                  <span class="label-text font-medium">{gettext("Original Work")}</span>
                </label>
                <div class="relative">
                  <div
                    :if={@parent_play_id}
                    class="input input-bordered flex items-center justify-between gap-2 h-auto min-h-[2.5rem] py-1.5"
                  >
                    <span class="text-sm truncate">{@parent_play_label}</span>
                    <button
                      type="button"
                      phx-click="clear_parent"
                      class="btn btn-ghost btn-xs btn-circle shrink-0"
                      title={gettext("Clear")}
                    >
                      <.icon name="hero-x-mark-mini" class="size-3.5" />
                    </button>
                  </div>
                  <div :if={!@parent_play_id}>
                    <input
                      type="text"
                      name="parent_play_search"
                      value={@parent_play_search}
                      phx-change="suggest_parent"
                      phx-debounce="200"
                      placeholder={gettext("Search by title or code...")}
                      class="input input-bordered w-full"
                      autocomplete="off"
                    />
                    <ul
                      :if={@parent_play_suggestions != []}
                      class="absolute z-20 mt-1 w-full bg-base-100 border border-base-300 rounded-box shadow-lg max-h-64 overflow-y-auto"
                    >
                      <li :for={sugg <- @parent_play_suggestions}>
                        <button
                          type="button"
                          phx-click="pick_parent"
                          phx-value-id={sugg.id}
                          phx-value-label={sugg.title}
                          class="w-full text-left px-3 py-2 hover:bg-base-200 transition-colors"
                        >
                          <div class="text-sm font-medium text-base-content truncate">
                            {sugg.title}
                          </div>
                          <div class="text-xs text-base-content/70 truncate mt-0.5">
                            {sugg.code}
                          </div>
                        </button>
                      </li>
                    </ul>
                    <p
                      :if={@parent_play_search == ""}
                      class="mt-1 text-xs text-base-content/70"
                    >
                      {gettext("Type to search for a play")}
                    </p>
                    <p
                      :if={@parent_play_search != "" && @parent_play_suggestions == []}
                      class="mt-1 text-xs text-base-content/70"
                    >
                      {gettext("No plays found")}
                    </p>
                  </div>
                  <input
                    type="hidden"
                    name={@form[:parent_play_id].name}
                    value={@parent_play_id || ""}
                  />
                </div>
              </div>
            </div>
          </div>
        </.card>

        <.card id="form-authorship" title={gettext("Authorship and publication")}>
          <div class="space-y-4">
            <div class="grid grid-cols-1 gap-4 md:grid-cols-2">
              <div>
                <label class="label" for={@form[:author_name].id}>
                  <span class="label-text font-medium">{gettext("Author Name")}</span>
                </label>
                <.input field={@form[:author_name]} type="text" />
              </div>
              <div>
                <label class="label" for={@form[:author_sort].id}>
                  <span class="label-text font-medium">
                    {gettext("Author (sort)")}
                    <button
                      type="button"
                      phx-click="copy_field"
                      phx-value-source="author_name"
                      phx-value-target="author_sort"
                      class="btn btn-ghost btn-xs ml-1 font-normal"
                    >
                      <.icon name="hero-clipboard-document-mini" class="size-3.5" />
                      {gettext("Copy from Author Name")}
                    </button>
                  </span>
                </label>
                <.input
                  field={@form[:author_sort]}
                  type="text"
                  placeholder={gettext("Surname, Name")}
                />
              </div>
            </div>

            <div class="grid grid-cols-1 gap-4 md:grid-cols-2">
              <div>
                <label class="label" for={@form[:language].id}>
                  <span class="label-text font-medium">{gettext("Language")}</span>
                </label>
                <.input field={@form[:language]} type="select" options={language_options()} />
              </div>
              <div>
                <label class="label" for={@form[:author_attribution].id}>
                  <span class="label-text font-medium">{gettext("Attribution")}</span>
                </label>
                <div :if={@attribution_mode == :select}>
                  <.input
                    field={@form[:author_attribution]}
                    type="select"
                    options={attribution_options()}
                  />
                </div>
                <div :if={@attribution_mode == :custom} class="flex items-center gap-2">
                  <div class="flex-1">
                    <.input
                      field={@form[:author_attribution]}
                      type="text"
                      placeholder={gettext("Custom attribution...")}
                    />
                  </div>
                  <button
                    type="button"
                    phx-click="set_attribution_mode"
                    phx-value-mode="select"
                    class="btn btn-ghost btn-sm font-normal"
                  >
                    <.icon name="hero-list-bullet-mini" class="size-4" />
                    {gettext("Predefined values")}
                  </button>
                </div>
              </div>
            </div>

            <div class="grid grid-cols-1 gap-4 md:grid-cols-3">
              <div>
                <label class="label" for={@form[:pub_place].id}>
                  <span class="label-text font-medium">{gettext("Publication Place")}</span>
                </label>
                <.input field={@form[:pub_place]} type="text" />
              </div>
              <div>
                <label class="label" for={@form[:publication_date].id}>
                  <span class="label-text font-medium">{gettext("Publication Date")}</span>
                </label>
                <.input
                  field={@form[:publication_date]}
                  type="text"
                  placeholder="e.g. 2023 or 01-01-2023"
                />
              </div>
            </div>

            <div class="grid grid-cols-1 gap-4 md:grid-cols-2">
              <div>
                <label class="label" for={@form[:publisher].id}>
                  <span class="label-text font-medium">{gettext("Publisher")}</span>
                </label>
                <.input field={@form[:publisher]} type="text" />
              </div>
              <div>
                <label class="label" for={@form[:authority].id}>
                  <span class="label-text font-medium">{gettext("Authority")}</span>
                </label>
                <.input
                  field={@form[:authority]}
                  type="text"
                  placeholder={gettext("Institutional authority")}
                />
              </div>
            </div>

            <div>
              <label class="label" for={@form[:availability_note].id}>
                <span class="label-text font-medium">{gettext("Availability Note")}</span>
              </label>
              <.input
                field={@form[:availability_note]}
                type="textarea"
                placeholder={gettext("Usage terms and citation info")}
              />
            </div>
          </div>
        </.card>

        <.card :if={@live_action == :edit} id="form-numbering" title={gettext("Numbering")}>
          <div class="grid gap-4 sm:grid-cols-3">
            <.input
              field={@form[:numbering_type]}
              type="select"
              label={gettext("What is numbered")}
              options={PlayLabels.numbering_type_options()}
            />
            <.input
              field={@form[:numbering_restart]}
              type="select"
              label={gettext("The count starts again")}
              options={PlayLabels.numbering_restart_options()}
            />
            <.input
              field={@form[:numbering_manual]}
              type="checkbox"
              label={gettext("Numbers typed by hand (never recounted)")}
            />
          </div>
          <div :if={@numbering_changes} role="alert" class="mt-2 text-sm text-warning">
            {ngettext(
              "%{count} verse or paragraph will be renumbered. Save again to confirm.",
              "%{count} verses or paragraphs will be renumbered. Save again to confirm.",
              @numbering_changes
            )}
            <input type="hidden" name="play[confirm_numbering]" value={@numbering_changes} />
          </div>
        </.card>

        <.card id="form-playcode" title={gettext("Only in Playcode")}>
          <div class="space-y-4">
            <div :if={@variant_count > 0}>
              <.input
                field={@form[:show_variants]}
                type="checkbox"
                label={gettext("Show variant readings")}
              />
              <p class="mt-1 text-xs text-base-content/70">
                {ngettext(
                  "Shows readers the play's one variant; the TEI file always keeps it.",
                  "Shows readers the play's %{count} variants; the TEI file always keeps them.",
                  @variant_count
                )}
              </p>
            </div>

            <div>
              <label class="label" for={@form[:team_note].id}>
                <span class="label-text font-medium">{gettext("Team note")}</span>
              </label>
              <.input field={@form[:team_note]} type="textarea" />
              <p class="mt-1 text-xs text-base-content/70">
                {gettext(
                  "Only the team reads it: it is printed nowhere and never written to the TEI file."
                )}
              </p>
            </div>
          </div>
        </.card>

        <.card id="form-project" title={gettext("Project & Editorial")}>
          <div class="space-y-3">
            <div>
              <label class="label" for={@form[:project_description].id}>
                <span class="label-text font-medium">{gettext("Project Description")}</span>
              </label>
              <.input
                field={@form[:project_description]}
                type="textarea"
                placeholder={gettext("Description of the digitization project")}
              />
            </div>
            <div>
              <label class="label" for={@form[:editorial_declaration].id}>
                <span class="label-text font-medium">{gettext("Editorial Declaration")}</span>
              </label>
              <.input
                field={@form[:editorial_declaration]}
                type="textarea"
                placeholder={gettext("Editorial methodology and approach")}
              />
            </div>
          </div>
        </.card>

        <.card id="form-research" title={gettext("Research Metadata")}>
          <div class="space-y-3">
            <div>
              <label class="label" for={@form[:form].id}>
                <span class="label-text font-medium">{gettext("Form")}</span>
              </label>
              <.input field={@form[:form]} type="select" options={PlayLabels.form_options(@play)} />
              <p class="mt-1 text-xs text-base-content/70">
                {gettext("Automatic follows the text: verse when it has any verse lines.")}
              </p>
            </div>
            <div>
              <label class="label" for={@form[:historical_time].id}>
                <span class="label-text font-medium">{gettext("Historical Time")}</span>
              </label>
              <.input
                field={@form[:historical_time]}
                type="select"
                options={PlayLabels.historical_time_options()}
              />
            </div>
            <div>
              <label class="label" for={@form[:historical_time_note].id}>
                <span class="label-text font-medium">{gettext("Historical Time Note")}</span>
              </label>
              <.input
                field={@form[:historical_time_note]}
                type="textarea"
                placeholder={gettext("When the action is set, and the evidence for it")}
              />
            </div>
            <div>
              <label class="label">
                <span class="label-text font-medium">{gettext("Composition Date")}</span>
              </label>
              <div class="flex items-center gap-2">
                <.input
                  field={@form[:composition_date_from]}
                  type="number"
                  placeholder={gettext("From")}
                />
                <span class="text-base-content/70">–</span>
                <.input
                  field={@form[:composition_date_to]}
                  type="number"
                  placeholder={gettext("To")}
                />
              </div>
            </div>
            <div>
              <label class="label" for={@form[:composition_date_note].id}>
                <span class="label-text font-medium">{gettext("Composition Date Note")}</span>
              </label>
              <.input
                field={@form[:composition_date_note]}
                type="textarea"
                placeholder={gettext("Competing datings, and the evidence for each")}
              />
            </div>
          </div>
        </.card>

        <.card id="form-notes" title={gettext("Notes on the edition")}>
          <div class="space-y-3">
            <p class="text-xs text-base-content/70">
              {gettext(
                "Written in the TEI file's header, not shown to readers. Empty a box to remove its note."
              )}
            </p>
            <div :for={{note, i} <- Enum.with_index(edition_note_boxes(@form))}>
              <label class="label" for={"play_edition_notes_#{i}"}>
                <span class="label-text font-medium">{gettext("Note %{n}", n: i + 1)}</span>
              </label>
              <textarea
                id={"play_edition_notes_#{i}"}
                name="play[edition_notes][]"
                rows="3"
                class="w-full textarea"
              >{note}</textarea>
            </div>
          </div>
        </.card>

        <.card id="form-revisions" title={gettext("Revision history")}>
          <div class="space-y-3">
            <p class="text-xs text-base-content/70">
              {gettext(
                "Who revised the TEI file and when, written in its header, not shown to readers. Separate several revisers with a semicolon."
              )}
            </p>
            <.inputs_for :let={change} field={@form[:revisions]}>
              <input type="hidden" name={"#{@form.name}[revisions_order][]"} value={change.index} />
              <div class="grid grid-cols-1 items-end gap-2 md:grid-cols-[6rem_1fr_1fr_1fr_auto]">
                <.input field={change[:date]} type="text" label={gettext("Date")} />
                <.input field={change[:people]} type="text" label={gettext("Revisers")} />
                <.input field={change[:description]} type="text" label={gettext("What was done")} />
                <.input field={change[:note]} type="text" label={gettext("Note")} />
                <button
                  type="button"
                  name={"#{@form.name}[revisions_delete][]"}
                  value={change.index}
                  phx-click={JS.dispatch("change")}
                  class="btn btn-ghost btn-xs text-error mb-2"
                >
                  {gettext("Remove")}
                </button>
              </div>
            </.inputs_for>
            <input type="hidden" name={"#{@form.name}[revisions_delete][]"} />
            <button
              type="button"
              name={"#{@form.name}[revisions_order][]"}
              value="new"
              phx-click={JS.dispatch("change")}
              class="btn btn-ghost btn-xs"
            >
              {gettext("Add change")}
            </button>
          </div>
        </.card>

        <.card id="form-funding" title={gettext("Funding & Licence")}>
          <div class="space-y-3">
            <div>
              <label class="label" for={@form[:sponsor].id}>
                <span class="label-text font-medium">{gettext("Sponsor")}</span>
              </label>
              <.input
                field={@form[:sponsor]}
                type="text"
                placeholder={gettext("Sponsoring organization")}
              />
            </div>
            <div>
              <label class="label" for={@form[:funder].id}>
                <span class="label-text font-medium">{gettext("Funder")}</span>
              </label>
              <.input
                field={@form[:funder]}
                type="textarea"
                placeholder={gettext("Funding organization(s) and grant references")}
              />
            </div>
            <div>
              <label class="label" for={@form[:licence_url].id}>
                <span class="label-text font-medium">{gettext("Licence URL")}</span>
              </label>
              <.input
                field={@form[:licence_url]}
                type="text"
                placeholder="https://creativecommons.org/licenses/..."
              />
            </div>
            <div>
              <label class="label" for={@form[:licence_text].id}>
                <span class="label-text font-medium">{gettext("Licence Text")}</span>
              </label>
              <.input
                field={@form[:licence_text]}
                type="text"
                placeholder={gettext("e.g. CC BY-NC-ND 4.0")}
              />
            </div>
          </div>
        </.card>

        <%!-- Stays at the window's foot while the form scrolls. --%>
        <div
          id="save-bar"
          class="sticky bottom-0 z-20 flex flex-wrap items-center gap-3 rounded-box border border-base-300 bg-base-100 px-4 py-3 shadow-lg"
        >
          <button type="submit" class="btn btn-primary">
            {gettext("Save Play")}
          </button>
          <.link navigate={~p"/admin/plays"} class="btn btn-ghost">
            {gettext("Cancel")}
          </.link>
          <span role="status" class="text-sm font-medium text-warning">
            {if dirty?(@live_action, @form, @parent_play_id, @play), do: gettext("Unsaved changes")}
          </span>
        </div>
      </.form>
    </.page>
    """
  end

  defp sections(live_action) do
    [
      {"form-titles", gettext("Titles and code")},
      {"form-relationship", gettext("Work Relationship")},
      {"form-authorship", gettext("Authorship and publication")},
      live_action == :edit && {"form-numbering", gettext("Numbering")},
      {"form-playcode", gettext("Only in Playcode")},
      {"form-project", gettext("Project & Editorial")},
      {"form-research", gettext("Research Metadata")},
      {"form-notes", gettext("Notes on the edition")},
      {"form-revisions", gettext("Revision history")},
      {"form-funding", gettext("Funding & Licence")}
    ]
    |> Enum.filter(& &1)
  end

  # A new play is all unsaved, so only an edit says so.
  defp dirty?(:edit, form, parent_play_id, play),
    do: form.source.changes != %{} or parent_play_id != play.parent_play_id

  defp dirty?(_new, _form, _parent_play_id, _play), do: false

  # One box per note and an empty one for a new note. While the form is being edited the
  # boxes are what was typed, blanks included (the changeset drops them), so a box being
  # emptied stays and no new box appears per keystroke.
  defp edition_note_boxes(form) do
    notes = form.params["edition_notes"] || form[:edition_notes].value || []
    if List.last(notes) == "", do: notes, else: notes ++ [""]
  end
end
