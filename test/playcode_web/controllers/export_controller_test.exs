defmodule PlaycodeWeb.ExportControllerTest do
  @moduledoc "The downloads at /export/:id/* that staff's preview offers, draft or complete."
  use PlaycodeWeb.ConnCase, async: true

  import Playcode.ImportHelpers

  setup %{conn: conn} do
    play =
      import_tei!(
        tei(
          title: "Obra descargable",
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>REY</speaker><l n="1">Verso de prueba</l></sp></div1>)
        )
      )

    # An import is a draft, and a draft downloads as a complete play does.
    %{conn: log_in_user(conn, Playcode.TestFixtures.user_fixture()), play: play}
  end

  # A play without a text has no download: a test about what surrounds the text gives its
  # play one line.
  @a_line ~s(<div1 type="acto" n="1"><sp><speaker>A</speaker><l n="1">Verso.</l></sp></div1>)

  defp attachment(conn), do: conn |> get_resp_header("content-disposition") |> List.first()

  describe "a play without a text" do
    for format <- ~w(html pdf epub), base <- ~w(export admin) do
      # The admin's twin goes back to the admin page its link was on.
      test "has no #{format} under /#{base}: back to where it was offered, with the notice",
           %{conn: conn} do
        play = Playcode.TestFixtures.play_without_text_fixture()

        {path, back} =
          if unquote(base) == "export",
            do: {"/export/#{play.id}/#{unquote(format)}", ~p"/plays/#{play.code}"},
            else:
              {"/admin/plays/#{play.id}/export/#{unquote(format)}", ~p"/admin/plays/#{play.id}"}

        conn = get(conn, path)
        assert redirected_to(conn) == back

        assert Phoenix.Flash.get(conn.assigns.flash, :info) ==
                 t("EMOTHE does not hold the text of this play.")
      end
    end

    test "its TEI file downloads", %{conn: conn} do
      play = Playcode.TestFixtures.play_without_text_fixture()
      assert response(get(conn, "/export/#{play.id}/tei"), 200) =~ "<body>"
    end
  end

  test "the TEI download is the play's TEI, as a named attachment", %{conn: conn, play: play} do
    conn = get(conn, ~p"/export/#{play.id}/tei")

    assert xml_texts(response(conn, 200), "l") == ["Verso de prueba"]
    assert attachment(conn) == ~s(attachment; filename="#{play.code}.xml")
  end

  test "the HTML download is a standalone page with the text", %{conn: conn, play: play} do
    conn = get(conn, ~p"/export/#{play.id}/html")

    body = response(conn, 200)
    assert body =~ "<!DOCTYPE html>"
    assert body =~ "Obra descargable"
    assert body =~ "Verso de prueba"
    assert attachment(conn) == ~s(attachment; filename="#{play.code}.html")
  end

  test "the EPUB download is an e-book carrying the text", %{conn: conn, play: play} do
    conn = get(conn, ~p"/export/#{play.id}/epub")

    assert {:ok, files} = :zip.unzip(response(conn, 200), [:memory])
    text = Enum.map_join(files, fn {_name, content} -> content end)
    assert text =~ "Obra descargable"
    assert text =~ "Verso de prueba"
    assert attachment(conn) == ~s(attachment; filename="#{play.code}.epub")
  end

  # A division's closing formula, printed after its text as the TEI file and the play page
  # carry it.
  test "the HTML and EPUB downloads print the closing formula", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>REY</speaker><l n="1">Verso de prueba</l></sp><trailer>FIN DEL PRIMER ACTO</trailer></div1>)
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    assert response(get(conn, ~p"/export/#{play.id}/html"), 200) =~ "FIN DEL PRIMER ACTO"

    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    assert Enum.any?(files, fn {_name, content} -> content =~ "FIN DEL PRIMER ACTO" end)
  end

  test "the downloads print an act's closing formula after its scenes", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><div2 type="escena"><head>Escena 1</head><sp><speaker>REY</speaker><l n="1">Verso de prueba</l></sp></div2><trailer>FIN DEL PRIMER ACTO</trailer></div1>)
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    assert response(get(conn, ~p"/export/#{play.id}/html"), 200) =~
             ~r/Verso de prueba.*FIN DEL PRIMER ACTO/s

    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    assert Enum.any?(files, fn {_name, content} ->
             content =~ ~r/Verso de prueba.*FIN DEL PRIMER ACTO/s
           end)
  end

  # The Broken Heart's "A Song" and "The Epilogue" head their stanzas, centred and in
  # italics as a closing formula is.
  test "the HTML and EPUB downloads print a verse group's heading before its lines", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>ITHOCLES</speaker><lg type="free"><head>A <emph>Song</emph></head><l n="1">Can you paint a thought?</l></lg></sp></div1>)
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for text <- [html, epub_text(files)] do
      assert text =~ ~r{<div class="trailer">A <em>Song</em></div>\s*<div class="verse-line}
    end
  end

  # As emothe.uv.es set it: centred, in italics, an italic word in it set upright.
  test "the HTML and EPUB downloads set the closing formula centred and in italics",
       %{conn: conn, play: play} do
    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    {_name, epub_css} = Enum.find(files, fn {name, _} -> List.to_string(name) =~ "style.css" end)

    for css <- [html, epub_css] do
      assert css =~ ~r/\.trailer \{[^}]*text-align: center/
      assert css =~ ~r/\.trailer \{[^}]*font-style: italic/
      assert css =~ ~r/\.trailer em \{[^}]*font-style: normal/
    end
  end

  # BUPE writes a "cover" item in every spine; one the manifest lacks makes epubcheck, and a
  # strict ingestion, refuse the book.
  test "the EPUB's spine names only items in its manifest", %{conn: conn, play: play} do
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    {_name, opf} = Enum.find(files, fn {name, _} -> List.to_string(name) =~ ~r/\.opf$/ end)

    ids = for [_, id] <- Regex.scan(~r/<item id="([^"]+)"/, opf), into: MapSet.new(), do: id
    spine = for [_, id] <- Regex.scan(~r/<itemref idref="([^"]+)"/, opf), do: id

    assert spine != []
    assert Enum.reject(spine, &MapSet.member?(ids, &1)) == []
  end

  # The edition's publisher, as the front matter's "Publication" names it. BUPE writes the
  # package with plain EEx, so an "&" left unescaped makes it ill-formed.
  test "the EPUB names the edition's publisher in its metadata, escaped",
       %{conn: conn, play: play} do
    {:ok, play} =
      Playcode.Catalogue.update_play(play, %{
        "title" => "Romeo & Juliet",
        "publisher" => "Norton & Company"
      })

    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    {_name, opf} = Enum.find(files, fn {name, _} -> List.to_string(name) =~ ~r/\.opf$/ end)

    assert opf =~ ~s(<dc:publisher id="publisher">Norton &amp; Company</dc:publisher>)

    for {name, content} <- files,
        String.ends_with?(to_string(name), [".opf", ".ncx", "nav.xhtml"]) do
      assert {:ok, _} = Saxy.SimpleForm.parse_string(content), "#{name} is not well-formed"
    end
  end

  # As the play page and the published site name them, in the downloads' English.
  # The project direction stays in the file's header only (2026-11-25).
  test "the HTML and EPUB downloads name each editor's role", %{conn: conn, play: play} do
    for {name, role, position} <- [
          {"Joan Oleza", "principal", 1},
          {"Violeta Ros", "translator", 2}
        ] do
      {:ok, _} =
        Playcode.Catalogue.create_play_editor(%{
          play_id: play.id,
          person_name: name,
          role: role,
          position: position
        })
    end

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for {format, text} <- [html: html, epub: epub_text(files)] do
      # The part of the work before who did it, as on the published site, since 2026-11-23.
      assert text =~ ~s{<span class="role">Translation:</span> Violeta Ros}, "#{format}"
      refute text =~ "Joan Oleza", "#{format}"
    end
  end

  # Both stylesheets reset every margin, so each must set a paratext's paragraphs apart and
  # style the notes on the edition as it styles the publication details.
  test "the HTML and EPUB downloads style a paratext's paragraphs and the notes on the edition",
       %{conn: conn, play: play} do
    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    {_name, epub_css} = Enum.find(files, fn {name, _} -> List.to_string(name) =~ "style.css" end)

    for {format, css} <- [html: html, epub: epub_css] do
      assert css =~ ~r/\.paratext p \+ p \{[^}]*margin-top/, "#{format}: paratext paragraphs"
      assert css =~ ~r/\.edition-notes \{[^}]*margin/, "#{format}: notes on the edition"
    end

    # An e-reader whose own stylesheet predates HTML5 lays these out inline.
    assert epub_css =~ ~r/header, section, aside \{[^}]*display: block/
  end

  # The corpus holds 18,616 lines and paragraphs spoken aside and 1,755 only partly so, and
  # no speech that is: the downloads marked only a speech, so they marked none of them.
  test "the HTML and EPUB downloads mark a line spoken aside, and the words of one partly so",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><sp><speaker>REY</speaker>
            <l n="1"><seg type="aside">Todo aparte</seg></l>
            <l n="2">Dicho <seg type="aside">entre dientes</seg> y alto</l>
            <l n="3">Verso dicho</l>
            <p><seg type="aside">Prosa aparte</seg></p>
            <p>Prosa <seg type="aside">medio aparte</seg> final</p>
            <p>Prosa dicha</p>
          </sp></div1>
          """
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    {_name, epub} = Enum.find(files, fn {_, content} -> content =~ "Verso dicho" end)
    {_name, epub_css} = Enum.find(files, fn {name, _} -> List.to_string(name) =~ "style.css" end)

    for {format, body, css} <- [{:html, html, html}, {:epub, epub, epub_css}] do
      assert body =~ ~s(<div class="verse-line aside"><span class="content">Todo aparte),
             "#{format}: a whole verse"

      assert body =~ ~s(<div class="prose-block aside">Prosa aparte),
             "#{format}: a whole paragraph"

      assert body =~
               ~s(<div class="verse-line"><span class="content">Dicho <span class="aside">entre dientes</span> y alto),
             "#{format}: a verse partly aside marks its words, not the line"

      assert body =~
               ~s(<div class="prose-block">Prosa <span class="aside">medio aparte</span> final),
             "#{format}: a paragraph partly aside"

      assert body =~ ~s(<div class="verse-line"><span class="content">Verso dicho), "#{format}"
      assert body =~ ~s(<div class="prose-block">Prosa dicha), "#{format}"

      assert css =~ ~r/\.verse-line\.aside[^{]*\{[^}]*border-left/, "#{format}: the line's bar"
      assert css =~ ~r/span\.aside \{[^}]*underline/, "#{format}: the words' mark"
    end
  end

  # The form as every page names it: `is_verse` alone said a play set by hand to verse and
  # prose was verse.
  test "the HTML and EPUB downloads print the form a curator set", %{conn: conn, play: play} do
    {:ok, play} = Playcode.Catalogue.update_play(play, %{"form" => "mixed"})

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for body <- [html | Enum.map(files, &elem(&1, 1))], body =~ ~s(class="verse-info") do
      assert body =~ ~r{<p class="verse-info">Verse and prose · 1 verses?</p>}
    end

    assert html =~ ~s(class="verse-info")
  end

  test "the downloads name a prose play's form when it has a verse count", %{
    conn: conn,
    play: play
  } do
    {:ok, play} = Playcode.Catalogue.update_play(play, %{"form" => "prose"})

    assert response(get(conn, ~p"/export/#{play.id}/html"), 200) =~
             ~s(<p class="verse-info">Prose</p>)
  end

  # A quarter of the corpus's stage directions bring their own parentheses, "(Vase.)";
  # the outputs that add them printed those as "((Vase.))".
  test "the downloads put parentheses only around a stage direction without them",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><stage>(Vase.)</stage><stage>Sale Ana.</stage><stage>[Sale Blas.]</stage>
          <sp><speaker>REY</speaker><l n="1">Verso de prueba</l></sp></div1>
          """
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for {body, where} <- [{html, "HTML"}, {epub_text(files), "EPUB"}] do
      assert body =~ ~s{<div class="stage-direction">(Vase.)</div>}, where
      assert body =~ ~s{<div class="stage-direction">(Sale Ana.)</div>}, where
      assert body =~ ~s{<div class="stage-direction">[Sale Blas.]</div>}, where
    end
  end

  test "the downloads print a speech's opening stage direction on the speaker's line",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>Acto I</head>
          <sp><speaker>MARTA</speaker><stage>(A Felipe.)</stage><l n="1">Et avec quelle rapidité</l><stage>Sale.</stage></sp>
          <sp><stage>Canta.</stage><l n="2">Sin nombre</l></sp></div1>
          """
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for {body, where} <- [{html, "HTML"}, {epub_text(files), "EPUB"}] do
      assert body =~
               ~s{<div class="speaker">MARTA <span class="stage-direction">(A Felipe.)</span></div>},
             where

      assert body =~ ~s{<div class="stage-direction">(Sale.)</div>}, where
      assert body =~ ~s{<div class="stage-direction">(Canta.)</div>}, where
    end

    assert html =~ ~r/\.speaker \.stage-direction \{[^}]*text-transform: none/
  end

  # A verse's number is the file's text since 2026-11-08 ("3-4"), no longer an integer, so
  # the downloads and the comparison escape it like any other text.
  test "the downloads escape a verse's number", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div1 type="acto" n="1"><head>ACTO I</head>
          <sp><speaker>REY</speaker><l n="3&amp;4">Verso de prueba</l></sp></div1>
          """
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for {body, where} <- [{html, "HTML"}, {epub_text(files), "EPUB"}] do
      assert body =~ ~s{<span class="line-number">3&amp;4</span>}, where
    end
  end

  # A text not parted into acts is one `play` division (21 plays); the play page heads it
  # as an act, and the downloads headed a titled one as a scene, with no page break.
  test "the downloads head a play division as an act", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: """
          <div type="play"><head>La farsa entera</head>
          <sp><speaker>REY</speaker><l n="1">Verso de prueba</l></sp></div>
          """
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for {body, where} <- [{html, "HTML"}, {epub_text(files), "EPUB"}] do
      assert body =~ ~r{<h2 class="act-heading"[^>]*>La farsa entera</h2>}, where
    end
  end

  # As the published site prints them, in the downloads' English.
  test "the HTML and EPUB downloads print the dating and the historical time",
       %{conn: conn, play: play} do
    {:ok, play} =
      Playcode.Catalogue.update_play(play, %{
        "composition_date_from" => 1600,
        "composition_date_to" => 1601,
        "composition_date_note" => "¿1600? y ¿1601?",
        "historical_time" => "siglo_xvi",
        "historical_time_note" => "reinado de Felipe II"
      })

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    epub = Enum.map_join(files, fn {_name, content} -> content end)

    for {format, text} <- [html: html, epub: epub],
        expected <- ["1600–1601", "¿1600? y ¿1601?", "16th century", "reinado de Felipe II"] do
      assert text =~ expected, "#{format} lacks #{expected}"
    end

    # The historical time first, as the site's title page and the play page list them.
    for {format, text} <- [html: html, epub: epub] do
      assert text =~ ~r/Historical time:.*Composition:/s, "#{format} lists composition first"
    end
  end

  test "the HTML and EPUB downloads print a prose break as a new line, and its numbers",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>REY</speaker><p n="5">Uno, <lb/>dos <lb n="6"/>tres.</p></sp></div1>)
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    epub = Enum.map_join(files, fn {_name, content} -> content end)

    assert html =~ ~s(<span class="pn">5</span>Uno,<br>dos <span class="pn">6</span>tres.)
    assert epub =~ ~s(<span class="pn">5</span>Uno,<br/>dos <span class="pn">6</span>tres.)
  end

  test "the HTML and EPUB downloads print the outline in order, each list its own entries",
       %{conn: conn} do
    play = outline_xml() |> import_tei!() |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    assert in_order?(html, outline_headings())
    assert occurrences(html, "de hombre") == 1
    assert occurrences(html, "Músicos") == 1

    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    book = epub_text(files)
    assert in_order?(book, outline_headings())
    assert occurrences(book, "de hombre") == 1
    assert occurrences(book, "Músicos") == 1
  end

  # The book's chapters in its spine's order, as a reader turns the pages.
  defp epub_text(files) do
    chapters =
      Map.new(files, fn {name, content} -> {Path.basename(to_string(name), ".xhtml"), content} end)

    {_name, opf} =
      Enum.find(files, fn {name, _} -> String.ends_with?(to_string(name), ".opf") end)

    for [_, idref] <- Regex.scan(~r/<itemref[^>]*idref="([^"]+)"/, opf),
        into: "",
        do: Map.get(chapters, idref, "")
  end

  # After the cast list, as the play page and the published site print it.
  test "the HTML and EPUB downloads print the scene of the action after the cast list",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: @a_line,
          front: """
          <div type="elenco"><castList><castItem><role xml:id="DON">Don Juan</role></castItem></castList></div>
          <set><head>SCENE:</head><p>An English wood.</p></set>
          """
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    assert [_before_cast, after_cast] = String.split(html, "Don Juan")
    assert after_cast =~ ~r/SCENE:.*An English wood\./s
    refute html =~ ~r/An English wood.*An English wood/s

    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    assert Enum.any?(files, fn {_name, content} ->
             content =~ ~r/Don Juan.*SCENE:.*An English wood\./s
           end)
  end

  test "the HTML and EPUB downloads print italics outside the text as italics", %{conn: conn} do
    play =
      import_tei!(
        tei(
          body: @a_line,
          source_desc:
            "<bibl><title>Aminta</title><note>Tasso. <emph>Aminta</emph>. Venezia.</note></bibl>",
          front: """
          <div type="dedicatoria"><head>A <emph>Damone</emph></head><p>Dedica <emph>Egle</emph>.</p></div>
          <div type="elenco"><head><emph>Dramatis Personae</emph></head><p>Hablan <emph>Fabia</emph>:</p><castList>
            <castItem><role xml:id="CORT"><emph>The courtiers</emph></role><roleDesc>(<emph>Spela</emph>), a servant</roleDesc></castItem>
          </castList><note><p>Con <emph>criados</emph>.</p></note></div>
          <set><p><emph>La Scena è in Atene.</emph></p></set>
          """
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    epub = Enum.map_join(files, fn {_name, content} -> content end)

    for {format, text} <- [html: html, epub: epub] do
      refute text =~ "&lt;&lt;", "#{format} prints the markers"

      for italic <-
            ~w(Aminta Damone Egle Spela Fabia criados) ++
              ["The courtiers", "La Scena è in Atene."],
          do: assert(text =~ "<em>#{italic}</em>", "#{format} lacks #{italic}")
    end
  end

  # Question 10: both downloads print a line break as a break, <br> in the HTML and <br/>
  # in the EPUB's XHTML.
  test "a paratext's line breaks are printed", %{conn: conn} do
    play =
      tei(
        body: @a_line,
        front:
          ~s(<div type="dedicatoria"><p>The banished cavaliers!<lb/>A roving blade!</p></div>)
      )
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    epub = Enum.map_join(files, fn {_name, content} -> content end)

    # A <br> in the HTML since 2026-10-16, the one rule for a line break that the play
    # text shares; it used to be the \n itself, shown by white-space: pre-line.
    assert html =~ "The banished cavaliers!<br>A roving blade!"
    assert epub =~ "The banished cavaliers!<br/>A roving blade!"
  end

  # Both downloads print a paratext's paragraphs as the file has them; the HTML used to run
  # them into one block, set apart only by its white-space: pre-line.
  test "the HTML and EPUB downloads print a paratext's paragraphs", %{conn: conn} do
    play =
      tei(body: @a_line, front: ~s(<div type="dedicatoria"><p>Al lector.</p><p>Vale.</p></div>))
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for {format, text} <- [html: html, epub: epub_text(files)] do
      assert text =~ ~r{<p>Al lector\.</p>\s*<p>Vale\.</p>},
             "#{format} runs the paragraphs together"
    end
  end

  # An EPUB chapter is XHTML: a note's line break is <br/> there, or the chapter does not
  # parse and a strict e-reader refuses the book.
  test "the EPUB prints a note's line break as XHTML", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><sp><speaker>REY</speaker><l n="1">Verso<note n="1" type="editor"><p>Q2 ho!<lb/>F1 who’s</p></note></l></sp></div1>)
      )
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()

    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for {name, content} <- files, String.ends_with?(to_string(name), ".xhtml") do
      assert {:ok, _} = Saxy.SimpleForm.parse_string(content), "#{name} is not XHTML"
    end

    assert Enum.map_join(files, &elem(&1, 1)) =~ "Q2 ho!<br/>F1 who’s"
  end

  test "a line break inside italics is printed inside them", %{conn: conn, play: play} do
    {:ok, _} =
      Playcode.Catalogue.create_paratext(%{
        play_id: play.id,
        kind: "dedicatoria",
        content: "C <<una\ndos>> fin"
      })

    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    epub = Enum.map_join(files, fn {_name, content} -> content end)

    refute epub =~ "&lt;&lt;"
    assert epub =~ "<em>una<br/>dos</em>"
  end

  # The paragraphs are split after the markers are read, so an italic run over a blank line
  # closes at the end of one paragraph and opens again in the next.
  test "an italic run over two paragraphs is printed in italics in both",
       %{conn: conn, play: play} do
    {:ok, _} =
      Playcode.Catalogue.create_paratext(%{
        play_id: play.id,
        kind: "dedicatoria",
        content: "<<Al lector.\n\nVale.>>"
      })

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    for {format, text} <- [html: html, epub: epub_text(files)] do
      refute text =~ "&lt;&lt;", "#{format} prints the markers"
      assert text =~ ~r{<p><em>Al lector\.</em></p>\s*<p><em>Vale\.</em></p>}, "#{format}"
    end
  end

  test "the paratexts after the text are printed after it", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div1 type="acto" n="1"><head>ACTO I</head><sp><speaker>A</speaker><p>Verso final.</p></sp></div1>),
        back: """
        <div type="epilogo"><head>EPILOGUE</head><p>The banished <emph>cavaliers</emph>!</p></div>
        <div type="colofon"><p>Loado sea.</p></div>
        """
      )
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

    assert [_text, after_text] = String.split(html, "Verso final.")
    assert after_text =~ ~r/EPILOGUE.*<em>cavaliers<\/em>.*Loado sea\./s

    # A chapter each, after the text's, in the reader's table of contents. A paratext with
    # no heading is named by its kind in the download's English, whatever the visitor's
    # language: this asserted the Spanish "Colofón" until 2026-11-06.
    {_name, toc} = Enum.find(files, fn {_name, content} -> content =~ ~s(epub:type="toc") end)

    assert Regex.scan(~r{<a href="[^"]+">([^<]+)</a>}, toc, capture: :all_but_first) ==
             [["Test Play"], ["ACTO I"], ["EPILOGUE"], ["Colophon"]]

    assert Enum.any?(files, fn {_name, content} ->
             content =~ "Loado sea." and content =~ "<title>Colophon</title>"
           end)
  end

  # Question 41: the Arte nuevo's dedication, the poem's opener, before its first line.
  test "a poem's opener is printed before its lines", %{conn: conn} do
    play =
      tei(
        body:
          ~s(<div type="poem"><opener><salute>Dirigido a la Academia de Madrid</salute></opener><lg><l n="1">Mándanme, ingenios nobles</l></lg></div>)
      )
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    epub = Enum.map_join(files, fn {_name, content} -> content end)

    assert html =~ ~r{Dirigido a la Academia de Madrid.*Mándanme, ingenios nobles}s
    assert epub =~ ~r{Dirigido a la Academia de Madrid.*Mándanme, ingenios nobles}s
  end

  # The researcher's review of 0756: its argument ends with a note.
  test "a paratext's note is printed after it", %{conn: conn} do
    play =
      tei(
        body: @a_line,
        back:
          ~s(<div type="argumento"><p>Argumento.</p><trailer>FIN</trailer><note><p>NOTA: Pierre Rotrou.</p></note></div>)
      )
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    epub = Enum.map_join(files, fn {_name, content} -> content end)

    assert html =~ ~r{Argumento\..*FIN.*NOTA: Pierre Rotrou\.}s
    assert epub =~ ~r{Argumento\..*FIN.*NOTA: Pierre Rotrou\.}s
  end

  # Question 30: the sonnet after Les Contents, as verse, with its closing formula.
  test "a paratext in verse is printed with its closing formula", %{conn: conn} do
    play =
      tei(
        body: @a_line,
        back: """
        <div type="epilogo"><head>SONNET</head>
          <lg><l>Réjouis-toi, Paris,</l><l>Un de tes citoyens</l></lg><trailer>FIN</trailer>
        </div>
        """
      )
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
    epub = Enum.map_join(files, fn {_name, content} -> content end)

    assert html =~
             ~r{Réjouis-toi, Paris,\s*(<br/?>)?\s*Un de tes citoyens.*<div class="trailer">FIN</div>}s

    assert epub =~ ~r{Réjouis-toi, Paris,<br/>Un de tes citoyens.*<div class="trailer">FIN</div>}s
  end

  # As the play page prints them: an asterisk in the line, the readings after the act's
  # notes; nothing for a play whose variants readers do not see.
  test "the HTML and EPUB downloads mark each variant and list it after the act's notes",
       %{conn: conn} do
    play =
      import_tei!(
        tei(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>REY</speaker><l n="1">Verso<app n="1"><lem wit="#A">Verso</lem><rdg wit="#B">Canto</rdg></app> de prueba<note n="1" type="editor"><p>Glosa.</p></note></l></sp></div1>)
        )
      )
      |> Playcode.TestFixtures.mark_complete!()

    html = response(get(conn, ~p"/export/#{play.id}/html"), 200)
    doc = LazyHTML.from_document(html)

    assert doc |> LazyHTML.query(~s(a[href="#var-1"])) |> LazyHTML.text() == "*"

    assert doc |> LazyHTML.query("#var-1 p") |> Enum.map(&LazyHTML.text/1) == [
             "A Verso",
             "B Canto"
           ]

    assert html =~ ~r{id="note-1".*id="var-1"}s

    # The asterisk is styled as the note's number is (the CSS has no browser to test in).
    # (The rule also names the Folio F's, `sup.folio`, which are as small.)
    assert html =~ ".nref, .vref, sup.folio {"

    epub = fn ->
      {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])
      Enum.map_join(files, fn {_name, content} -> content end)
    end

    epub_text = epub.()

    assert epub_text =~ ~s(<a epub:type="noteref" href="#var-1">*</a>)

    assert epub_text =~
             ~s(<aside epub:type="footnote" id="var-1"><p><i>A</i> Verso</p><p><i>B</i> Canto</p></aside>)

    {:ok, _} = Playcode.Catalogue.update_play(play, %{show_variants: false})
    refute response(get(conn, ~p"/export/#{play.id}/html"), 200) =~ "var-1"
    refute epub.() =~ "var-1"
  end

  # The downloads have no switch, so they print Hamlet's Folio passages, in grey between
  # their F's, rather than lose them (question 38).
  describe "Hamlet's Folio passages" do
    defp epub_text(conn, play) do
      {:ok, files} =
        :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

      Enum.map_join(files, fn {_name, content} -> content end)
    end

    test "the HTML and EPUB downloads print one in grey between its F's", %{conn: conn} do
      play =
        import_tei!(
          tei(
            body:
              ~s(<div1 type="acto" n="1"><sp><speaker>HAMLET</speaker><l n="316">O God, <app type="folio"><lem wit="#Q2"/><rdg wit="#F1">O</rdg></app> God,</l></sp></div1>)
          )
        )
        |> Playcode.TestFixtures.mark_complete!()

      html = response(get(conn, ~p"/export/#{play.id}/html"), 200)

      assert html =~
               ~s(O God, <sup class="folio">F</sup><span class="folio">O</span><sup class="folio">F</sup> God,)

      assert html =~ ".folio { color: #666; }"

      # The F is as small as a note's number, or a browser-default `sup` widens the line.
      assert html =~ ".nref, .vref, sup.folio { font-size: 0.7em; line-height: 0; }"

      epub = epub_text(conn, play)
      assert epub =~ ~s(<span class="folio">O</span>)
      assert epub =~ ".folio { color: #666; }"
      assert epub =~ "sup.folio { font-size: 0.7em; line-height: 0; }"
    end

    # Hamlet v. 2632: a passage inside an inline stage direction. The stage's span wraps
    # the passage's, as on the play page and the site, so an F stands inside the stage.
    test "the downloads put the F's of a passage inside a stage direction in its span",
         %{conn: conn} do
      folio = ~s(<code>&lt;span class="folio"&gt;</code>)
      folio_end = ~s(<code>&lt;/span&gt;</code>)
      f = ~s(<code>&lt;sup&gt;</code>F<code>&lt;/sup&gt;</code>)

      play =
        import_tei!(
          tei(
            body:
              ~s(<div1 type="acto" n="4"><sp><speaker>hamlet</speaker><p n="2631">Safely stowed. <stage type="delivery_">[Calling within#{folio}#{f} “Hamlet, Lord Hamlet!”#{f}#{folio_end}]</stage></p></sp></div1>)
          )
        )
        |> Playcode.TestFixtures.mark_complete!()

      html = response(get(conn, ~p"/export/#{play.id}/html"), 200)

      assert html =~ ~s(<span class="stage"><sup class="folio">F</sup></span>)

      assert html =~
               ~s(<span class="stage"><span class="folio">“Hamlet, Lord Hamlet!”</span></span>)

      epub = epub_text(conn, play)
      assert epub =~ ~s(<span class="stage"><sup class="folio">F</sup></span>)
    end
  end

  test "an archived play cannot be downloaded", %{conn: conn, play: play} do
    {:ok, _} = Playcode.Catalogue.delete_play(play)

    assert_error_sent 404, fn -> get(conn, ~p"/export/#{play.id}/tei") end
  end

  test "a draft downloads in every format", %{conn: conn, play: draft} do
    for format <- ~w(tei html epub pdf) do
      assert response(get(conn, "/export/#{draft.id}/#{format}"), 200), format
    end
  end

  # Question 24, answered on 19 October 2026: what the edition holds beside the play.
  describe "what the downloads print of the edition (question 24)" do
    test "the HTML and EPUB downloads name the play a translation translates", %{conn: conn} do
      %{translation: translation} = Playcode.TestFixtures.translation_family_fixture()

      html = response(get(conn, ~p"/export/#{translation.id}/html"), 200)

      assert html |> LazyHTML.from_document() |> LazyHTML.query(".original") |> LazyHTML.text() ==
               "Translation of Original Play"

      assert epub_text(conn, translation) =~
               ~s(<p class="original">Translation of <cite>Original Play</cite></p>)

      # A play linked with no kind names no relation, as the play page and the site do.
      {:ok, _} = Playcode.Catalogue.update_play(translation, %{relationship_type: nil})
      refute response(get(conn, ~p"/export/#{translation.id}/html"), 200) =~ ~s(class="original")
    end

    # A download is the edition as the site publishes it, so it names no draft original.
    test "a download names no draft original", %{conn: conn} do
      %{original: original, translation: translation} =
        Playcode.TestFixtures.translation_family_fixture()

      {:ok, _} = Playcode.Catalogue.update_play(original, %{is_complete: false})

      refute response(get(conn, ~p"/export/#{translation.id}/html"), 200) =~ "Original Play"
      refute epub_text(conn, translation) =~ "Original Play"

      refute response(get(conn, ~p"/admin/plays/#{translation.id}/export/html"), 200) =~
               "Original Play"
    end

    @list_wit ~s(<listWit><witness xml:id="Q1" n="Q1"><bibl type="edicion_antigua" subtype="suelta"><title>THE Tragicall Historie of HAMLET</title><pubPlace>London</pubPlace><date when="1603">1603</date></bibl></witness></listWit>)

    defp witness_play(opts) do
      [source_desc: @list_wit]
      |> Keyword.merge(opts)
      |> tei()
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()
    end

    test "the downloads print the witnesses of a play with variants", %{conn: conn} do
      play =
        witness_play(
          body:
            ~s(<div1 type="acto" n="1"><sp><speaker>REY</speaker><l n="1">Verso<app n="1"><lem wit="#Q1">Verso</lem><rdg wit="#B">Canto</rdg></app></l></sp></div1>)
        )

      doc = LazyHTML.from_document(response(get(conn, ~p"/export/#{play.id}/html"), 200))
      assert doc |> LazyHTML.query(".witnesses h2") |> LazyHTML.text() == "Witnesses"

      assert doc |> LazyHTML.query(".witnesses li") |> LazyHTML.text() =~
               "Tragicall Historie of HAMLET"

      assert epub_text(conn, play) =~ "Tragicall Historie of HAMLET"

      # Its variants hidden, no reading names the witnesses, so they stay out too.
      {:ok, _} = Playcode.Catalogue.update_play(play, %{show_variants: false})
      refute response(get(conn, ~p"/export/#{play.id}/html"), 200) =~ "Tragicall"
    end

    test "a critical apparatus after the text makes a critical edition; another appendix does not",
         %{conn: conn} do
      body = ~s(<div1 type="acto" n="1"><sp><speaker>REY</speaker><l n="1">Verso</l></sp></div1>)

      apparatus =
        witness_play(
          body: body,
          back:
            ~s(<div type="apendice"><head>Critical Apparatus</head><p>1 Verso] Canto Q1.</p></div>)
        )

      # EMOTHE0310's translator's note is an appendix after the text too.
      note =
        witness_play(
          body: body,
          back: ~s(<div type="apendice"><head>Nota del traductor</head><p>Una nota.</p></div>)
        )

      assert response(get(conn, ~p"/export/#{apparatus.id}/html"), 200) =~ "Tragicall"
      assert epub_text(conn, apparatus) =~ "Tragicall"
      refute response(get(conn, ~p"/export/#{note.id}/html"), 200) =~ "Tragicall"
      refute epub_text(conn, note) =~ "Tragicall"
    end

    defp publication_lines(html) do
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query(".publication p")
      |> Enum.map(&LazyHTML.text/1)
    end

    test "the downloads print the publication details, the identifiers, the licence and the project statement",
         %{conn: conn, play: play} do
      n = 100_000 + System.unique_integer([:positive])

      {:ok, play} =
        Playcode.Catalogue.update_play(play, %{
          code: "EMOTHE#{n}_Identificada",
          publisher: "Norton & Company",
          pub_place: "Valencia",
          publication_date: "2012",
          authority: "Universitat de València",
          licence_text: "CC BY-NC-ND 4.0",
          licence_url: "https://creativecommons.org/licenses/by-nc-nd/4.0/",
          availability_note: "Se ruega citar la procedencia.",
          project_description: "El proyecto EMOTHE.\n\nCarlos Muñoz Pons es responsable.",
          editorial_declaration: "Las presentes ediciones digitales están basadas…"
        })

      html = response(get(conn, ~p"/export/#{play.id}/html"), 200)

      assert publication_lines(html) == [
               "Publication: Norton & Company, Valencia, 2012",
               "Authority: Universitat de València",
               "Identifiers: EMOTHE#{n}_Identificada, EMOTHE #{n}",
               "Licence: CC BY-NC-ND 4.0 https://creativecommons.org/licenses/by-nc-nd/4.0/",
               "Se ruega citar la procedencia.",
               "El proyecto EMOTHE.",
               "Carlos Muñoz Pons es responsable."
             ]

      assert html =~ ~s(<a href="https://creativecommons.org/licenses/by-nc-nd/4.0/">)

      epub = epub_text(conn, play)
      assert epub =~ "Publication: Norton &amp; Company, Valencia, 2012"
      assert epub =~ "<p>Carlos Muñoz Pons es responsable.</p>"

      # The editorial statement, the same paragraph in every file, stays out (question 24).
      for text <- [html, epub], do: refute(text =~ "Las presentes ediciones")
    end

    # Question 26: the notes on the edition, after the sources, a paragraph each.
    test "the downloads print the notes on the edition", %{conn: conn, play: play} do
      # The section, not the stylesheet's rule for it, which every page carries.
      refute response(get(conn, ~p"/export/#{play.id}/html"), 200) =~
               ~s(<section class="edition-notes">)

      {:ok, play} =
        Playcode.Catalogue.update_play(play, %{
          edition_notes: [
            "Con correcciones de <<Guillermo>> Carrascón.",
            "Texto base:\nQ1, 1604."
          ]
        })

      html = response(get(conn, ~p"/export/#{play.id}/html"), 200)

      assert html
             |> LazyHTML.from_document()
             |> LazyHTML.query(".edition-notes h3")
             |> Enum.map(&LazyHTML.text/1) == ["Notes on the edition"]

      assert html =~ "<p>Con correcciones de <em>Guillermo</em> Carrascón.</p>"
      assert html =~ "<p>Texto base:<br>Q1, 1604.</p>"

      epub = epub_text(conn, play)
      assert epub =~ "<p>Con correcciones de <em>Guillermo</em> Carrascón.</p>"
      assert epub =~ "<p>Texto base:<br/>Q1, 1604.</p>"
    end

    test "the downloads print only what the play has, and link a licence only to a web address",
         %{conn: conn, play: play} do
      # Every play has a library and a number since the code was split into them, so the
      # catalogue number is always printed beside the code.
      assert publication_lines(response(get(conn, ~p"/export/#{play.id}/html"), 200)) ==
               [
                 "Identifiers: #{play.code}, #{play.library} #{Playcode.Catalogue.Play.padded_number(play)}"
               ]

      {:ok, play} = Playcode.Catalogue.update_play(play, %{licence_url: "javascript:alert(1)"})
      html = response(get(conn, ~p"/export/#{play.id}/html"), 200)

      assert publication_lines(html) == [
               "Identifiers: #{play.code}, #{play.library} #{Playcode.Catalogue.Play.padded_number(play)}",
               "Licence: javascript:alert(1)"
             ]

      refute html =~ ~s(href="javascript:)
    end
  end

  # B2 (questions 44, 61): a shared line's later part lined up where the one before ended.
  describe "a shared line" do
    defp shared!(first, last, rend \\ nil) do
      rend = if rend, do: ~s( rend="#{rend}"), else: ""

      tei(
        body: """
        <div1 type="acto" n="1">
          <sp><speaker>ANA</speaker><l n="1" part="I"#{rend}>#{first}</l></sp>
          <sp><speaker>BLAS</speaker><l part="F">#{last}</l></sp>
        </div1>
        """
      )
      |> import_tei!()
      |> Playcode.TestFixtures.mark_complete!()
    end

    # Its step stays for a reader without scripts, and for a line with no room; the page's
    # script (site.js's, inlined) shows the lead where the line fits, once in the PDF.
    test "the HTML download keeps the step and carries the earlier part's words, hidden",
         %{conn: conn} do
      play = shared!("Verso", "partido")
      html = response(get(conn, ~p"/export/#{play.id}/html"), 200) |> LazyHTML.from_document()

      [part] = html |> LazyHTML.query(".verse-line .content.part-f") |> Enum.to_list()
      ghost = LazyHTML.query(part, ~s(.ghost[aria-hidden="true"]))
      assert ghost |> LazyHTML.text() |> String.trim() == "Verso"

      assert html |> LazyHTML.query("script") |> LazyHTML.text() =~ "E.align = function"
    end

    # An e-book reader may run no script: the EPUB lines a part up when the whole shared
    # line is 45 characters or less (question 61), and steps it in otherwise.
    test "the EPUB lines up a short shared line and steps in a long one", %{conn: conn} do
      for {last, aligned?} <- [{"qu'ai-je fait? Ah", true}, {"qu'ai-je fait? Ah!", false}] do
        play = shared!("Sire, miséricorde! Ô Dieux!", last)

        {:ok, files} =
          :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

        part =
          files
          |> Enum.map_join(fn {_name, content} -> content end)
          |> LazyHTML.from_document()
          |> LazyHTML.query(".verse-line .content")
          |> Enum.at(1)

        assert LazyHTML.attribute(part, "class") == [
                 if(aligned?, do: "content", else: "content part-f")
               ]

        assert part |> LazyHTML.query(".ghost") |> Enum.count() == 1 == aligned?
      end
    end

    # A later part encoded indented (es-1612 and others) is lined up as any other: the
    # lead alone places it, or it starts 2em past where the earlier part ended.
    test "the EPUB lines up an indented later part by its lead alone", %{conn: conn} do
      play =
        tei(
          body: """
          <div1 type="acto" n="1">
            <sp><speaker>ANA</speaker><l n="1" part="I">Verso</l></sp>
            <sp><speaker>BLAS</speaker><l part="F" rend="indent">partido</l></sp>
          </div1>
          """
        )
        |> import_tei!()
        |> Playcode.TestFixtures.mark_complete!()

      {:ok, files} = :zip.unzip(response(get(conn, ~p"/export/#{play.id}/epub"), 200), [:memory])

      part =
        files
        |> Enum.map_join(fn {_name, content} -> content end)
        |> LazyHTML.from_document()
        |> LazyHTML.query(".verse-line .content")
        |> Enum.at(1)

      assert LazyHTML.attribute(part, "class") == ["content"]
      assert part |> LazyHTML.query(".ghost") |> Enum.count() == 1
    end

    test "the HTML download's lead steps in after an indented opening part", %{conn: conn} do
      play = shared!("Verso", "partido", "indent")
      html = response(get(conn, ~p"/export/#{play.id}/html"), 200) |> LazyHTML.from_document()

      assert html |> LazyHTML.query(".ghost") |> LazyHTML.attribute("class") == ["ghost indent"]
    end
  end
end
