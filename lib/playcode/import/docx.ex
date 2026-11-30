defmodule Playcode.Import.Docx do
  @moduledoc """
  A .docx's text, `word/document.xml`, unpacked up to the size a play can have (the largest
  in the corpus is 4 MB) and refused past it: a small, highly compressed file could
  otherwise unpack into gigabytes. The size is counted while unpacking, since the one the
  file declares is the file's own word. And a .docx written from lines of text.
  """

  @document ~c"word/document.xml"
  @max_bytes 50_000_000
  @stored 0
  @deflated 8

  @word "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

  @doc "The fewest parts Word opens: one paragraph a line, with no styles."
  def from_lines(lines) do
    paragraphs =
      for line <- lines,
          do: {:"w:p", nil, [{:"w:r", nil, [{:"w:t", %{"xml:space" => "preserve"}, line}]}]}

    parts = [
      {~c"[Content_Types].xml",
       xml(
         {:Types, %{xmlns: "http://schemas.openxmlformats.org/package/2006/content-types"},
          [
            {:Default,
             %{
               Extension: "rels",
               ContentType: "application/vnd.openxmlformats-package.relationships+xml"
             }, nil},
            {:Default, %{Extension: "xml", ContentType: "application/xml"}, nil},
            {:Override,
             %{
               PartName: "/word/document.xml",
               ContentType:
                 "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"
             }, nil}
          ]}
       )},
      {~c"_rels/.rels",
       xml(
         {:Relationships,
          %{xmlns: "http://schemas.openxmlformats.org/package/2006/relationships"},
          [
            {:Relationship,
             %{
               Id: "rId1",
               Type:
                 "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument",
               Target: "word/document.xml"
             }, nil}
          ]}
       )},
      {@document, xml({:"w:document", %{"xmlns:w": @word}, [{:"w:body", nil, paragraphs}]})}
    ]

    {:ok, {_name, zip}} = :zip.create(~c"text.docx", parts, [:memory])
    zip
  end

  defp xml(element), do: XmlBuilder.document(element) |> XmlBuilder.generate(format: :none)

  def document_xml(path) do
    with {:ok, entries} <- :zip.list_dir(String.to_charlist(path)),
         {:ok, offset, packed_size} <- document_entry(entries),
         {:ok, file} <- File.open(path, [:read, :binary]) do
      try do
        unpack(file, offset, packed_size)
      after
        File.close(file)
      end
    end
  end

  defp document_entry(entries) do
    case for({:zip_file, @document, _info, _comment, offset, size} <- entries, do: {offset, size}) do
      [{offset, packed_size}] -> {:ok, offset, packed_size}
      _none_or_several -> {:error, {:missing_entry, @document}}
    end
  end

  defp unpack(file, offset, packed_size) do
    with {:ok,
          <<"PK\x03\x04", _version_and_flags::32, method::little-16, _times_and_sizes::128,
            name_length::little-16, extra_length::little-16>>} <- :file.pread(file, offset, 30),
         {:ok, packed} <- :file.pread(file, offset + 30 + name_length + extra_length, packed_size) do
      inflate(method, packed)
    else
      _unreadable -> {:error, :bad_zip}
    end
  end

  defp inflate(@stored, text) when byte_size(text) > @max_bytes, do: {:error, :too_large}
  defp inflate(@stored, text), do: {:ok, text}

  defp inflate(@deflated, packed) do
    zlib = :zlib.open()

    try do
      :ok = :zlib.inflateInit(zlib, -15)
      inflate_within_limit(zlib, :zlib.safeInflate(zlib, packed), [], 0)
    rescue
      ErlangError -> {:error, :bad_zip}
    after
      :zlib.close(zlib)
    end
  end

  defp inflate(_method, _packed), do: {:error, :bad_zip}

  defp inflate_within_limit(zlib, {status, chunk}, text, size) do
    size = size + IO.iodata_length(chunk)

    cond do
      size > @max_bytes -> {:error, :too_large}
      status == :finished -> {:ok, IO.iodata_to_binary([text, chunk])}
      true -> inflate_within_limit(zlib, :zlib.safeInflate(zlib, []), [text, chunk], size)
    end
  end
end
