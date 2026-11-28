defmodule Playcode.Import.WordLayout do
  @moduledoc """
  A .docx's paragraphs with the layout a reader sees: each run's italics, tabs as `"\\t"`, the
  paragraph's indents (in twips; a hanging first line is negative) and its alignment.

      [%{runs: [%{text: "FEBO  Será remedio casarte.", italic: false}],
         indent: 0, first_line: 0, align: "both"}, …]
  """

  @behaviour Saxy.Handler

  @doc "Pasted text as paragraphs: one per line, each one plain run."
  def paragraphs_from_text(text) do
    for line <- String.split(text, ~r/\r?\n/),
        do: %{runs: [%{text: line, italic: false}], indent: 0, first_line: 0, align: nil}
  end

  def paragraphs(path) do
    with {:ok, [{_name, xml}]} <-
           :zip.unzip(String.to_charlist(path), [:memory, {:file_list, [~c"word/document.xml"]}]),
         {:ok, state} <- Saxy.parse_string(xml, __MODULE__, %{path: [], done: [], p: nil, r: nil}) do
      {:ok, Enum.reverse(state.done)}
    end
  end

  @impl true
  def handle_event(:start_element, {name, attrs}, state) do
    {:ok, start(name, Map.new(attrs), state.path, %{state | path: [name | state.path]})}
  end

  def handle_event(:end_element, "w:p", %{p: p} = state) when p != nil do
    {:ok,
     %{pop(state) | p: nil, done: [%{p | runs: p.runs |> Enum.reverse() |> merge()} | state.done]}}
  end

  def handle_event(:end_element, "w:r", %{p: p, r: r} = state) when p != nil and r != nil do
    runs = if r.text == "", do: p.runs, else: [r | p.runs]
    {:ok, %{pop(state) | r: nil, p: %{p | runs: runs}}}
  end

  def handle_event(:end_element, _name, state), do: {:ok, pop(state)}

  def handle_event(:characters, chars, %{path: ["w:t" | _], r: r} = state) when r != nil,
    do: {:ok, %{state | r: %{r | text: r.text <> chars}}}

  def handle_event(_event, _data, state), do: {:ok, state}

  defp pop(state), do: %{state | path: tl(state.path)}

  defp start("w:p", _attrs, _path, state),
    do: %{state | p: %{runs: [], indent: 0, first_line: 0, align: nil}}

  defp start("w:r", _attrs, _path, %{p: p} = state) when p != nil,
    do: %{state | r: %{text: "", italic: false}}

  defp start("w:ind", attrs, ["w:pPr" | _], %{p: p} = state) when p != nil do
    indent = twips(attrs["w:left"] || attrs["w:start"])

    %{
      state
      | p: %{
          p
          | indent: indent,
            first_line: twips(attrs["w:firstLine"]) - twips(attrs["w:hanging"])
        }
    }
  end

  defp start("w:jc", attrs, ["w:pPr" | _], %{p: p} = state) when p != nil,
    do: %{state | p: %{p | align: attrs["w:val"]}}

  defp start("w:i", attrs, ["w:rPr", "w:r" | _], %{r: r} = state) when r != nil,
    do: %{state | r: %{r | italic: attrs["w:val"] not in ["0", "false"]}}

  defp start("w:tab", _attrs, ["w:r" | _], %{r: r} = state) when r != nil,
    do: %{state | r: %{r | text: r.text <> "\t"}}

  defp start(br, _attrs, ["w:r" | _], %{r: r} = state) when br in ["w:br", "w:cr"] and r != nil,
    do: %{state | r: %{r | text: r.text <> "\n"}}

  defp start(_name, _attrs, _path, state), do: state

  defp twips(nil), do: 0
  defp twips(value), do: value |> Integer.parse() |> elem(0)

  defp merge([%{italic: italic} = a, %{italic: italic} = b | rest]),
    do: merge([%{a | text: a.text <> b.text} | rest])

  defp merge([run | rest]), do: [run | merge(rest)]
  defp merge([]), do: []
end
