defmodule Playcode.Import.Docx do
  @moduledoc """
  A .docx's text, `word/document.xml`, unpacked only when the size the file declares for it
  is one a play can have (the largest in the corpus is 4 MB): a small, highly compressed
  file could otherwise unpack into gigabytes.
  """

  @document ~c"word/document.xml"
  @max_bytes 50_000_000

  def document_xml(path) do
    path = String.to_charlist(path)

    with {:ok, entries} <- :zip.list_dir(path),
         :ok <- fits(entries),
         {:ok, [{_name, xml}]} <- :zip.unzip(path, [:memory, {:file_list, [@document]}]) do
      {:ok, xml}
    else
      {:ok, []} -> {:error, {:missing_entry, @document}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp fits(entries) do
    case for({:zip_file, @document, info, _comment, _offset, _size} <- entries, do: elem(info, 1)) do
      [size] when size <= @max_bytes -> :ok
      [_size] -> {:error, :too_large}
      [] -> {:error, {:missing_entry, @document}}
    end
  end
end
