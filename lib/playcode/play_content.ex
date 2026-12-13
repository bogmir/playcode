defmodule Playcode.PlayContent do
  @moduledoc """
  The PlayContent context manages the structured content of plays:
  characters, divisions (acts/scenes), elements (speeches, verses, stage directions) and
  their notes. A note sits at a grapheme offset into its anchor's text (`anchor_text/1`);
  editing that text moves the note with its word.

  Every change to a play reaches `{:play_content_changed, play_id}` on its topic
  (`subscribe/1`) once it commits, whoever made it: Postgres notifies `play_changed`
  and `Playcode.Export.PlayChangeListener` calls `notify_changed/1`.
  """

  import Ecto.Query
  alias Playcode.Repo
  alias Playcode.Catalogue.Paratext

  alias Playcode.PlayContent.{
    CastListEntry,
    Character,
    Division,
    Element,
    ElementCharacter,
    InlineMarkup,
    Note,
    SplitVerses,
    Stanzas
  }

  alias Playcode.Witnesses

  @pubsub Playcode.PubSub

  @doc "Subscribe the calling process to content-change events for this play."
  def subscribe(play_id) do
    Phoenix.PubSub.subscribe(@pubsub, topic(play_id))
  end

  @doc "Stop the calling process's content-change events for this play."
  def unsubscribe(play_id), do: Phoenix.PubSub.unsubscribe(@pubsub, topic(play_id))

  @doc """
  Tells the play's subscribers that it changed. `Playcode.Export.PlayChangeListener`
  calls it for every `play_changed` notification from Postgres, so every writer reaches
  them, once its transaction commits.
  """
  def notify_changed(play_id) do
    Phoenix.PubSub.broadcast(@pubsub, topic(play_id), {:play_content_changed, play_id})
  end

  @doc """
  Refreshes what is derived from the content and stored on the play: its numbers, recounted
  by its numbering rule unless it is Manual (`Numbering.recount/1`), and its verse count.
  Every write below that can move them does it in its own transaction (`refreshing/3`), so
  a caller never has to; this is for a change to the play itself, its numbering rule.
  Subscribers hear of the edit from Postgres, on commit; the cached statistics go stale by
  themselves, with the play's `content_version`.
  """
  def refresh_derived(play_id) do
    Playcode.PlayContent.Numbering.recount(Repo.get!(Playcode.Catalogue.Play, play_id))
    Playcode.Catalogue.update_form_and_verse_count(play_id)
  end

  @doc """
  Runs `write` and refreshes the play's derived data (`refresh_derived/1`), all in one
  transaction: a write that fails half way leaves the numbers and the verse count as they
  were. Returns `{:ok, what write returned}`, or `{:error, reason}` when `write` called
  `Repo.rollback(reason)`. `refresh: false` skips the refresh, for an importer that settles
  the numbers itself once its whole text is in, or a write they do not count, as a stanza's
  type.
  """
  def refreshing(play_id, opts \\ [], write) do
    Repo.transaction(fn ->
      result = write.()
      if Keyword.get(opts, :refresh, true), do: refresh_derived(play_id)
      result
    end)
  end

  defp ok_or_rollback({:ok, value}), do: value
  defp ok_or_rollback({:error, reason}), do: Repo.rollback(reason)

  defp topic(play_id), do: "play_content:#{play_id}"

  defp get_play_row(schema, play_id, id) do
    case Ecto.UUID.cast(id) do
      {:ok, id} -> Repo.get_by(schema, id: id, play_id: play_id)
      :error -> nil
    end
  end

  @doc """
  The play's cast, in cast-list order.
  """
  def list_characters(play_id) do
    Character
    |> where(play_id: ^play_id)
    |> order_by(:position)
    |> Repo.all()
  end

  @doc """
  The play's character `id`, or nil. Scoped to the play because the id arrives from the
  browser: another play's character, a deleted one or a malformed id is nil.
  """
  def get_character(play_id, id), do: get_play_row(Character, play_id, id)

  @doc """
  Creates a character with its entry in a cast list; `attrs` carry its `play_id`, and may
  carry the list's `cast_list_id`, the entry's `group_heading` and `position`. With no list
  named, the entry goes in the play's first, made at the head of the outline when the play
  has none. Its `xml_id` must be unique in the play. `refresh: false` as in `refreshing/3`.
  """
  def create_character(attrs, opts \\ []) do
    refreshing(attr(attrs, :play_id), opts, fn ->
      with {:ok, character} <-
             %Character{id: attrs[:id]} |> Character.changeset(attrs) |> Repo.insert(),
           {:ok, _entry} <-
             create_entry(
               %{
                 play_id: character.play_id,
                 cast_list_id:
                   attr(attrs, :cast_list_id) || first_cast_list_id(character.play_id),
                 character_id: character.id,
                 name: character.name,
                 description: character.description,
                 group_heading: attr(attrs, :group_heading),
                 position: attr(attrs, :position)
               },
               refresh: false
             ) do
        Repo.get!(Character, character.id)
      else
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end

  defp attr(attrs, key), do: Map.get(attrs, key) || Map.get(attrs, to_string(key))

  defp first_cast_list_id(play_id) do
    case list_cast_lists(play_id) do
      [list | _] ->
        list.id

      [] ->
        {:ok, list} =
          create_division(%{play_id: play_id, type: "elenco", position: head_position(play_id)},
            refresh: false
          )

        list.id
    end
  end

  # A position before every top-level item of the play: its divisions and its paratexts.
  defp head_position(play_id) do
    first =
      Enum.min(
        [
          Repo.one(
            from d in Division,
              where: d.play_id == ^play_id and is_nil(d.parent_id),
              select: min(d.position)
          ),
          Repo.one(from p in Paratext, where: p.play_id == ^play_id, select: min(p.position))
        ]
        |> Enum.reject(&is_nil/1),
        fn -> 1 end
      )

    first - 1
  end

  @doc """
  The play's character with this `xml_id`, the id `<sp who>` cites, or nil.
  """
  def find_character_by_xml_id(play_id, xml_id) do
    Repo.get_by(Character, play_id: play_id, xml_id: xml_id)
  end

  @doc """
  A character's changeset, for a form.
  """
  def change_character(%Character{} = character, attrs \\ %{}) do
    Character.changeset(character, attrs)
  end

  @doc """
  Updates a character. `refresh: false` as in `refreshing/3`.
  """
  def update_character(%Character{} = character, attrs, opts \\ []) do
    refreshing(character.play_id, opts, fn ->
      with {:ok, character} <- character |> Character.changeset(attrs) |> Repo.update() do
        case first_entry(character) do
          nil ->
            :ok

          entry ->
            entry
            |> CastListEntry.changeset(%{
              name: character.name,
              description: character.description
            })
            |> Repo.update!()
        end

        sync_characters(character.play_id)
        Repo.get!(Character, character.id)
      else
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end

  defp first_entry(%Character{id: id, play_id: play_id}) do
    play_id
    |> list_cast_lists()
    |> Enum.flat_map(& &1.entries)
    |> Enum.find(&(&1.character_id == id))
  end

  @doc """
  Deletes a character, and with it every speech's assignment to it.
  """
  def delete_character(%Character{} = character) do
    refreshing(character.play_id, fn -> character |> Repo.delete() |> ok_or_rollback() end)
  end

  @doc """
  The play's cast lists (its `elenco` divisions) in outline order: a list before, between
  or after the acts by its own position, a list inside an act at its act's place, then by
  its own. Each with its entries in order, their characters loaded.
  """
  def list_cast_lists(play_id) do
    Division
    |> where(play_id: ^play_id, type: "elenco")
    |> join(:left, [d], act in Division, on: act.id == d.parent_id)
    |> order_by([d, act],
      asc: coalesce(act.position, d.position),
      asc: fragment("? IS NOT NULL", d.parent_id),
      asc: d.position,
      asc: d.id
    )
    |> preload(entries: :character)
    |> Repo.all()
  end

  @doc "As `get_character/2`, for a cast list: nil for any division that is not one."
  def get_cast_list(play_id, id) do
    case get_division(play_id, id) do
      %Division{type: "elenco"} = list -> list
      _other -> nil
    end
  end

  @doc "As `get_character/2`, for a cast list entry."
  def get_entry(play_id, id), do: get_play_row(CastListEntry, play_id, id)

  @doc """
  Creates an entry; `attrs` carry its `play_id` and `cast_list_id`, and its `character_id`
  unless it names no one. With no `position` it stands last in its list.
  """
  def create_entry(attrs, opts \\ []) do
    attrs = Map.new(attrs, fn {key, value} -> {to_string(key), value} end)

    attrs =
      if attrs["position"] in [nil, ""],
        do: Map.put(attrs, "position", next_entry_position(attrs["cast_list_id"])),
        else: attrs

    refreshing(attrs["play_id"], opts, fn ->
      entry =
        %CastListEntry{} |> CastListEntry.changeset(attrs) |> Repo.insert() |> ok_or_rollback()

      sync_characters(entry.play_id)
      entry
    end)
  end

  defp next_entry_position(cast_list_id) do
    CastListEntry
    |> where(cast_list_id: ^cast_list_id)
    |> select([e], coalesce(max(e.position), -1) + 1)
    |> Repo.one()
  end

  @doc """
  Puts the play's entries in the order of `keys`, the Characters tab's rows: `"list:<id>"`
  for a list's heading, `"entry:<id>"` for an entry, which goes in the list whose key is
  before it. A key not of this play's is dropped, and an entry after one; an entry the keys
  leave out keeps its turn in its list after those named. The characters follow their
  first entries.
  """
  def reorder_entries(play_id, keys) do
    lists = list_cast_lists(play_id)
    entries = lists |> Enum.flat_map(& &1.entries) |> Map.new(&{"entry:#{&1.id}", &1})
    list_ids = MapSet.new(lists, &"list:#{&1.id}")

    {named, _list} =
      Enum.flat_map_reduce(keys, nil, fn key, list ->
        cond do
          key in list_ids -> {[], String.replace_prefix(key, "list:", "")}
          list && entries[key] -> {[{list, entries[key]}], list}
          true -> {[], nil}
        end
      end)

    named = Enum.uniq_by(named, fn {_list, entry} -> entry.id end)
    moved = MapSet.new(named, fn {_list, entry} -> entry.id end)
    named_in = Enum.group_by(named, &elem(&1, 0), &elem(&1, 1))
    now = DateTime.utc_now(:second)

    refreshing(play_id, fn ->
      for list <- lists,
          entries = Map.get(named_in, list.id, []) ++ Enum.reject(list.entries, &(&1.id in moved)),
          {entry, position} <- Enum.with_index(entries),
          {entry.cast_list_id, entry.position} != {list.id, position} do
        CastListEntry
        |> where(id: ^entry.id)
        |> Repo.update_all(set: [cast_list_id: list.id, position: position, updated_at: now])
      end

      sync_characters(play_id)
    end)

    :ok
  end

  @doc """
  Removes an entry from its list. A character's last entry takes the character with it,
  unless the character speaks: then it is refused, `{:error, {:speaking, [name]}}`, as its
  speeches would point at no one listed.
  """
  def delete_entry(%CastListEntry{} = entry) do
    # The character this entry is the last of, if any.
    last =
      entry.character_id &&
        not Repo.exists?(
          where(CastListEntry, [e], e.character_id == ^entry.character_id and e.id != ^entry.id)
        ) && Repo.get(Character, entry.character_id)

    if last && Repo.exists?(where(ElementCharacter, character_id: ^last.id)) do
      {:error, {:speaking, [last.name]}}
    else
      refreshing(entry.play_id, fn ->
        Repo.delete!(entry)
        if last, do: Repo.delete!(last)
        sync_characters(entry.play_id)
        entry
      end)
    end
  end

  @doc "An entry's changeset, for a form."
  def change_entry(%CastListEntry{} = entry, attrs \\ %{}),
    do: CastListEntry.changeset(entry, attrs)

  @doc """
  Updates an entry; its character follows when it is the character's first.
  `character: {character, attrs}` updates the character it names first, in the same
  transaction, so the entry's name and description are what it keeps.
  """
  def update_entry(%CastListEntry{} = entry, attrs, opts \\ []) do
    refreshing(entry.play_id, fn ->
      case Keyword.get(opts, :character) do
        {character, character_attrs} ->
          character |> update_character(character_attrs, refresh: false) |> ok_or_rollback()

        nil ->
          :ok
      end

      entry = entry |> CastListEntry.changeset(attrs) |> Repo.update() |> ok_or_rollback()
      sync_characters(entry.play_id)
      entry
    end)
  end

  @doc """
  Copies each character's name, description and place from its first entry in outline
  order: the name the speaker pickers and the statistics give, the description the API
  gives, the order the characters are listed in. Only a character that differs is written.
  """
  def sync_characters(play_id) do
    firsts =
      play_id
      |> list_cast_lists()
      |> Enum.flat_map(& &1.entries)
      |> Enum.filter(& &1.character_id)
      |> Enum.uniq_by(& &1.character_id)
      |> Enum.with_index()

    for {entry, position} <- firsts,
        character = entry.character,
        {character.name, character.description, character.position} !=
          {entry.name, entry.description, position} do
      Character
      |> where(id: ^character.id)
      |> Repo.update_all(
        set: [
          name: entry.name,
          description: entry.description,
          position: position,
          updated_at: DateTime.utc_now(:second)
        ]
      )
    end

    :ok
  end

  @doc """
  The parts of the play's split verses out of order (`SplitVerses.out_of_order/1`). Every
  verse line it stores is walked, in reading order act by act: an act's own, then its
  children's, cast lists included, at any depth of stanza.
  """
  def split_verses_out_of_order(play_id) do
    play_id
    |> reading_order()
    |> SplitVerses.out_of_order_in_rows()
  end

  @doc """
  The play's verse lines and prose paragraphs in reading order, as `Metrics.items/1` walks
  them (a top-level division's own text, then its children's), read light, without
  preloads: what counting numbers needs. Each row is `%{id, type, part, line_number,
  content, speech_id, act_id, scene_id}`: the speech it belongs to (nil outside one), its
  top-level division, and its child division (nil in the top-level division's own text).
  """
  def reading_order(play_id) do
    {top_rows, children, place} = rows_in_reading_order(play_id)

    Enum.flat_map(top_rows, fn element ->
      {_rank, act_id, scene_id} = place[element.division_id]
      leaves(element, nil, children, %{act_id: act_id, scene_id: scene_id})
    end)
  end

  defp rows_in_reading_order(play_id) do
    place =
      for {act, i} <- Enum.with_index(list_top_divisions(play_id)),
          {division, j} <- Enum.with_index([act | act.children]),
          into: %{},
          do: {division.id, {{i, j}, act.id, if(j > 0, do: division.id)}}

    children =
      Repo.all(
        from e in Element,
          where: e.play_id == ^play_id,
          select:
            map(e, [
              :id,
              :parent_id,
              :division_id,
              :position,
              :type,
              :part,
              :line_number,
              :content,
              :verse_type
            ])
      )
      |> Enum.sort_by(& &1.position)
      |> Enum.group_by(& &1.parent_id)

    top_rows = children |> Map.get(nil, []) |> Enum.sort_by(&elem(place[&1.division_id], 0))
    {top_rows, children, place}
  end

  @doc """
  The ids of the line groups `fill_stanza_type/2` would give the type of `stanza`, a line
  group: the play's line groups after it in reading order that have none, up to the first
  that has one (`Stanzas.fill_down/2`).
  """
  def stanzas_to_fill(%Element{type: "line_group"} = stanza) do
    {top_rows, children, _place} = rows_in_reading_order(stanza.play_id)

    stanzas =
      top_rows
      |> Enum.flat_map(&with_descendants(&1, children))
      |> Enum.filter(&(&1.type == "line_group"))

    types =
      stanzas
      |> Enum.map(& &1.verse_type)
      |> Stanzas.fill_down(Enum.find_index(stanzas, &(&1.id == stanza.id)))

    for {type, row} <- Enum.zip(types, stanzas), type != row.verse_type, do: row.id
  end

  @doc """
  Gives the type of `stanza`, a line group, to the line groups `ids`, as
  `stanzas_to_fill/1` names them: `{:ok, count}` of the line groups after it given the type.
  """
  def fill_stanza_type(%Element{type: "line_group"} = stanza, ids) do
    refreshing(stanza.play_id, [refresh: false], fn ->
      {count, _rows} =
        Repo.update_all(
          from(e in Element,
            where: e.id in ^ids and e.play_id == ^stanza.play_id and e.type == "line_group"
          ),
          set: [verse_type: stanza.verse_type, updated_at: DateTime.utc_now(:second)]
        )

      count
    end)
  end

  defp with_descendants(row, children),
    do: [row | Enum.flat_map(Map.get(children, row.id, []), &with_descendants(&1, children))]

  defp leaves(%{type: type} = element, speech_id, _children, where)
       when type in ["verse_line", "prose"] do
    [
      element
      |> Map.take([:id, :type, :part, :line_number, :content])
      |> Map.merge(where)
      |> Map.put(:speech_id, speech_id)
    ]
  end

  defp leaves(element, speech_id, children, where) do
    speech_id = if element.type == "speech", do: element.id, else: speech_id

    children
    |> Map.get(element.id, [])
    |> Enum.flat_map(&leaves(&1, speech_id, children, where))
  end

  @doc """
  The play's top-level divisions in order, each with its children in order.
  """
  def list_top_divisions(play_id) do
    Division
    |> where(play_id: ^play_id)
    |> where([d], is_nil(d.parent_id))
    |> order_by(:position)
    |> Repo.all()
    |> Repo.preload(children: from(d in Division, order_by: d.position))
  end

  @doc """
  As `get_character/2`, for a division.
  """
  def get_division(play_id, id), do: get_play_row(Division, play_id, id)

  @doc """
  Creates a division; `attrs` carry its `play_id`, and its `parent_id` for a scene.
  `refresh: false` as in `refreshing/3`.
  """
  def create_division(attrs, opts \\ []) do
    refreshing(attr(attrs, :play_id), opts, fn ->
      %Division{id: attrs[:id]} |> Division.changeset(attrs) |> Repo.insert() |> ok_or_rollback()
    end)
  end

  @doc """
  A division's changeset, for a form.
  """
  def change_division(%Division{} = division, attrs \\ %{}) do
    Division.changeset(division, attrs)
  end

  @doc """
  Updates a division. Its notes keep their place in its title (`carry_notes/3`).
  """
  def update_division(%Division{} = division, attrs) do
    refreshing(division.play_id, fn ->
      division
      |> Division.changeset(attrs)
      |> update_anchor(division_id: division.id)
      |> ok_or_rollback()
    end)
  end

  @doc """
  Deletes a division with its scenes, its cast lists and every element in them, and the
  characters left with no entry in any list. Refused, `{:error, {:speaking, names}}`, while
  one of those characters speaks: its speeches would point at no one listed.
  """
  def delete_division(%Division{} = division) do
    case stranded(division) do
      {[], silent} ->
        refreshing(division.play_id, fn ->
          Repo.delete!(division)
          Character |> where([c], c.id in ^silent) |> Repo.delete_all()
          sync_characters(division.play_id)
          division
        end)

      {speaking, _silent} ->
        {:error, {:speaking, Enum.map(speaking, & &1.name)}}
    end
  end

  @doc """
  What deleting `division` does to the cast: the characters whose every entry is in it or
  in its own lists, the names of those who speak (`delete_division/1` refuses then), and
  how many of the rest go with it.
  """
  def deletion_effect(%Division{} = division) do
    {speaking, silent} = stranded(division)
    %{speaking: Enum.map(speaking, & &1.name), removed: length(silent)}
  end

  # The characters `division` holds every entry of: `{speaking, silent ids}`.
  defp stranded(division) do
    lists =
      Division
      |> where(play_id: ^division.play_id, type: "elenco")
      |> where([d], d.id == ^division.id or d.parent_id == ^division.id)
      |> select([d], d.id)
      |> Repo.all()

    ids =
      CastListEntry
      |> where([e], e.play_id == ^division.play_id and not is_nil(e.character_id))
      |> group_by([e], e.character_id)
      |> having([e], fragment("bool_and(?)", e.cast_list_id in ^lists))
      |> select([e], e.character_id)
      |> Repo.all()

    speaking =
      Character
      |> where([c], c.id in ^ids)
      |> where([c], c.id in subquery(ElementCharacter |> select([ec], ec.character_id)))
      |> order_by(:position)
      |> Repo.all()

    {speaking, ids -- Enum.map(speaking, & &1.id)}
  end

  @doc """
  Puts an act's scenes and cast lists in the order of `ids`. An id that is not one of the
  act's children is dropped; a child the ids leave out keeps its turn after them.
  """
  def reorder_children(%Division{} = act, ids) do
    children = Division |> where(parent_id: ^act.id) |> order_by([:position, :id]) |> Repo.all()

    {:ok, _} =
      refreshing(act.play_id, fn ->
        renumber(children, ids, & &1.id)
        sync_characters(act.play_id)
      end)

    :ok
  end

  @doc false
  # `rows` (of one table or several) renumbered 0.. in the order `keys` name them by
  # `key_of`, those not named after, in their order; only a row whose place moves is written.
  def renumber(rows, keys, key_of) do
    by_key = Map.new(rows, &{key_of.(&1), &1})
    named = keys |> Enum.map(&by_key[&1]) |> Enum.reject(&is_nil/1) |> Enum.uniq()
    now = DateTime.utc_now(:second)

    Repo.transaction(fn ->
      for {row, position} <- Enum.with_index(named ++ (rows -- named)),
          row.position != position do
        row.__struct__
        |> where(id: ^row.id)
        |> Repo.update_all(set: [position: position, updated_at: now])
      end
    end)
  end

  @doc """
  The position after the last division under `parent_id`, or at the top level when nil.
  """
  def next_division_position(play_id, parent_id \\ nil) do
    query = Division |> where(play_id: ^play_id)

    query =
      if parent_id,
        do: where(query, parent_id: ^parent_id),
        else: where(query, [d], is_nil(d.parent_id))

    query |> select([d], coalesce(max(d.position), -1) + 1) |> Repo.one()
  end

  @doc """
  The division's top-level elements in order, three levels deep (speech, line group,
  verse), each with its speakers in order.
  """
  def list_elements_for_division(division_id) do
    ec_preload = from(ec in ElementCharacter, order_by: ec.position, preload: :character)

    Element
    |> where(division_id: ^division_id)
    |> where([e], is_nil(e.parent_id))
    |> order_by(:position)
    |> Repo.all()
    |> Repo.preload(
      element_characters: ec_preload,
      children:
        from(e in Element,
          order_by: e.position,
          preload: [
            element_characters: ^ec_preload,
            children:
              ^from(c in Element,
                order_by: c.position,
                preload: [
                  element_characters: ^ec_preload,
                  children:
                    ^from(v in Element,
                      order_by: v.position,
                      preload: [element_characters: ^ec_preload]
                    )
                ]
              )
          ]
        )
    )
  end

  @doc """
  Up to 50 of the play's elements whose text or speaker label contains `query`,
  case-insensitively, with their division. A query shorter than two bytes finds nothing.
  """
  def search_elements(play_id, query) when is_binary(query) and byte_size(query) >= 2 do
    pattern = "%#{query}%"

    from(e in Element,
      where: e.play_id == ^play_id,
      where: ilike(e.content, ^pattern) or ilike(e.speaker_label, ^pattern),
      left_join: d in assoc(e, :division),
      preload: [division: d],
      order_by: [e.position],
      limit: 50
    )
    |> Repo.all()
  end

  def search_elements(_play_id, _query), do: []

  @doc """
  The element `id` with its speakers in order. Raises when there is none.
  """
  def get_element!(id) do
    Repo.get!(Element, id)
    |> Repo.preload(
      element_characters: from(ec in ElementCharacter, order_by: ec.position, preload: :character)
    )
  end

  @doc """
  As `get_character/2`, for an element, with its speakers in order.
  """
  def get_element(play_id, id) do
    case get_play_row(Element, play_id, id) do
      nil ->
        nil

      element ->
        Repo.preload(element,
          element_characters:
            from(ec in ElementCharacter, order_by: ec.position, preload: :character)
        )
    end
  end

  @doc """
  Creates an element; `attrs` carry its `play_id`, `division_id` and `parent_id`.

  Options: `characters: ids` gives a speech its speakers (`set_element_characters/2`) in the
  same transaction, and `refresh: false` is as in `refreshing/3`.
  """
  def create_element(attrs, opts \\ []) do
    refreshing(attr(attrs, :play_id), opts, fn ->
      %Element{id: attrs[:id]}
      |> Element.changeset(attrs)
      |> Repo.insert()
      |> ok_or_rollback()
      |> speakers(opts)
    end)
  end

  # The speakers a speech is saved with; any other element has none.
  defp speakers(%Element{type: "speech"} = element, opts) do
    case Keyword.fetch(opts, :characters) do
      {:ok, character_ids} -> put_characters(element.id, character_ids)
      :error -> :ok
    end

    element
  end

  defp speakers(element, _opts), do: element

  @doc """
  An element's changeset, for a form.
  """
  def change_element(%Element{} = element, attrs \\ %{}) do
    Element.changeset(element, attrs)
  end

  @doc """
  Updates an element. Its notes keep their place in its text (`carry_notes/3`). The options
  are `create_element/2`'s.
  """
  def update_element(%Element{} = element, attrs, opts \\ []) do
    refreshing(element.play_id, opts, fn ->
      element |> update_element_row(attrs) |> ok_or_rollback() |> speakers(opts)
    end)
  end

  @doc """
  Sets every one of `elements` (of one play) to the speaker label `label`, all or none, the
  derived data refreshed once.
  """
  def set_speaker_labels(elements, label) do
    with_play(elements, fn play_id ->
      refreshing(play_id, fn ->
        for element <- elements,
            do: element |> update_element_row(%{speaker_label: label}) |> ok_or_rollback()
      end)
    end)
  end

  @doc """
  Deletes an element and the elements under it.
  """
  def delete_element(%Element{} = element) do
    with {:ok, [deleted]} <- delete_elements([element]), do: {:ok, deleted}
  end

  @doc """
  Deletes `elements` (of one play) and the elements under them, all or none, the derived
  data refreshed once.
  """
  def delete_elements(elements) do
    with_play(elements, fn play_id ->
      refreshing(play_id, fn -> Enum.map(elements, &delete_element_row/1) end)
    end)
  end

  defp delete_element_row(element) do
    # As the row stands now: deleting the line before it may have handed it an aside's start.
    element = Repo.reload(element) || element
    if Element.asides_started(element) > 0, do: hand_on_aside(element)
    element |> Repo.delete() |> ok_or_rollback()
  end

  defp update_element_row(element, attrs),
    do: element |> Element.changeset(attrs) |> update_anchor(element_id: element.id)

  defp with_play([], _fun), do: {:ok, []}

  # Only that play is refreshed, so rows of another would be left with stale numbers.
  defp with_play(rows, fun) do
    [play_id] = rows |> Enum.map(& &1.play_id) |> Enum.uniq()
    fun.(play_id)
  end

  # `element` starts an aside and is going: the line or paragraph after it in its speech,
  # if it continued that aside, starts it now, rather than joining whatever aside came
  # before (docs/superpowers/specs/2026-10-25-aside-chains-design.md).
  defp hand_on_aside(element) do
    case next_in_speech(element) do
      %Element{is_aside: true, aside_continues: true} = next ->
        {:ok, _} = update_element_row(next, %{aside_continues: false})

      _none ->
        :ok
    end
  end

  defp next_in_speech(element) do
    rows = Repo.all(from e in Element, where: e.division_id == ^element.division_id)
    by_id = Map.new(rows, &{&1.id, &1})
    children = rows |> Enum.sort_by(& &1.position) |> Enum.group_by(& &1.parent_id)

    speech_id =
      case by_id[element.parent_id] do
        %{type: "line_group", parent_id: speech_id} -> speech_id
        parent -> parent && parent.id
      end

    children
    |> Map.get(speech_id, [])
    |> Enum.flat_map(&spoken_lines(&1, children))
    |> Enum.drop_while(&(&1.id != element.id))
    |> Enum.at(1)
  end

  defp spoken_lines(%{type: type} = line, _children) when type in ~w(verse_line prose), do: [line]

  defp spoken_lines(element, children),
    do: children |> Map.get(element.id, []) |> Enum.flat_map(&spoken_lines(&1, children))

  @doc """
  As `get_character/2`, for a note: nil for another play's note, a deleted one or a
  malformed id.
  """
  def get_note(play_id, id), do: get_play_row(Note, play_id, id)

  @doc "The notes on an element or a division, in text order."
  def list_notes(%Element{id: id}), do: notes_query() |> where(element_id: ^id) |> Repo.all()
  def list_notes(%Division{id: id}), do: notes_query() |> where(division_id: ^id) |> Repo.all()

  defp notes_query, do: from(n in Note, order_by: [n.offset, n.position])

  @doc "How many variants (`Note.variant?/1`) the play has."
  def count_variants(play_id) do
    from(n in Note, where: n.play_id == ^play_id and n.type == ^Note.variant())
    |> Repo.aggregate(:count)
  end

  @doc """
  Creates a note; `attrs` carry its `play_id` and its `element_id` or `division_id`. It goes
  after the notes already at its offset, whatever `position` says.
  """
  def create_note(attrs),
    do: %Note{} |> Note.changeset(attrs) |> put_next_position() |> Repo.insert()

  @doc "A note's changeset, for a form."
  def change_note(%Note{} = note, attrs \\ %{}), do: Note.changeset(note, attrs)

  @doc """
  Updates a note. One moved to another offset goes after the notes already there; any
  other change leaves it where it is among them. A note deleted meanwhile comes back as
  `{:error, changeset}` with a stale error on `:id`.
  """
  def update_note(%Note{} = note, attrs) do
    changeset = Note.changeset(note, attrs)

    changeset =
      if Map.has_key?(changeset.changes, :offset),
        do: put_next_position(changeset),
        else: changeset

    Repo.update(changeset, stale_error_field: :id)
  end

  @doc "Deletes a note; one already deleted comes back as `{:error, changeset}`, not a raise."
  def delete_note(%Note{} = note), do: Repo.delete(note, stale_error_field: :id)

  # `position` orders the notes at one offset of one anchor, and the public numbering, the
  # pop-ups and the TEI export follow it, so a note must not tie with another.
  # ponytail: two curators adding at one word in the same instant can still tie; lock the
  # anchor's row if that ever happens.
  # TeiImport.collect_notes/5 numbers an imported play's notes by the same rule.
  defp put_next_position(%{valid?: true} = changeset) do
    offset = Ecto.Changeset.get_field(changeset, :offset)

    anchor =
      case {Ecto.Changeset.get_field(changeset, :element_id),
            Ecto.Changeset.get_field(changeset, :division_id)} do
        {nil, nil} -> nil
        {nil, division_id} -> {:division_id, division_id}
        {element_id, _} -> {:element_id, element_id}
      end

    case anchor do
      nil ->
        changeset

      {key, id} ->
        last =
          Repo.one(
            from n in Note,
              where: n.offset == ^offset and field(n, ^key) == ^id,
              select: max(n.position)
          )

        Ecto.Changeset.put_change(changeset, :position, (last || -1) + 1)
    end
  end

  defp put_next_position(changeset), do: changeset

  @doc """
  The text a note on `anchor` counts its offset in: a division's title, a speech's
  speaker label, any other element's content.
  """
  def anchor_text(%Division{title: title}), do: title
  def anchor_text(%Element{type: "speech", speaker_label: label}), do: label
  def anchor_text(%Element{content: content}), do: content

  # Saves an element's or a division's changeset and, in the same transaction, moves its
  # notes through the change to its text.
  defp update_anchor(changeset, where) do
    Repo.transaction(fn ->
      case Repo.update(changeset) do
        {:ok, updated} ->
          carry_notes(where, anchor_text(changeset.data), anchor_text(updated))
          updated

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
  end

  defp carry_notes(_where, same, same), do: :ok

  defp carry_notes(where, old, new) do
    diff = String.myers_difference(InlineMarkup.plain(old), InlineMarkup.plain(new))

    Note
    |> where(^where)
    |> Repo.all()
    |> Enum.each(fn note ->
      case carry(note.offset, diff) do
        offset when offset == note.offset -> :ok
        offset -> note |> Ecto.Changeset.change(offset: offset) |> Repo.update!()
      end
    end)
  end

  # Where offset `k` of the old text lands in the new one, through
  # String.myers_difference/2's script: a kept run carries it along (a note at the end of
  # a run stays after it), an insertion before it pushes it right, and a deletion holding
  # it leaves it where the deletion was.
  defp carry(k, diff) do
    {_old, new, landed} =
      Enum.reduce(diff, {0, 0, nil}, fn
        _step, {_old, _new, landed} = done when landed != nil ->
          done

        {:eq, run}, {old, new, nil} ->
          length = String.length(run)

          if k <= old + length,
            do: {old, new, new + k - old},
            else: {old + length, new + length, nil}

        {:ins, run}, {old, new, nil} ->
          {old, new + String.length(run), nil}

        {:del, run}, {old, new, nil} ->
          length = String.length(run)
          if k < old + length, do: {old, new, new}, else: {old + length, new, nil}
      end)

    landed || new
  end

  @doc """
  Shifts positions of elements at or after `from_position` up by 1,
  making room to insert a new element at `from_position`.
  """
  def shift_element_positions(division_id, parent_id, from_position) do
    query =
      Element
      |> where(division_id: ^division_id)
      |> where([e], e.position >= ^from_position)

    query =
      if parent_id,
        do: where(query, parent_id: ^parent_id),
        else: where(query, [e], is_nil(e.parent_id))

    Repo.update_all(query, inc: [position: 1])
  end

  @doc """
  The position after the last element under `parent_id` in the division, or at its top level when nil.
  """
  def next_element_position(division_id, parent_id \\ nil) do
    query = Element |> where(division_id: ^division_id)

    query =
      if parent_id,
        do: where(query, parent_id: ^parent_id),
        else: where(query, [e], is_nil(e.parent_id))

    query |> select([e], coalesce(max(e.position), -1) + 1) |> Repo.one()
  end

  @doc """
  Loads the full play content tree: divisions with nested elements, their notes and variants
  (`Note.variant?/1`) numbered in reading order, each kind in its own sequence, and each
  variant reading's sigla named (`Note.Reading`). Used for rendering the play text.

  `variants: false` leaves the variants out, as readers of a play whose `show_variants` is off
  see it.
  """
  def load_play_content(play_id, opts \\ []) do
    divisions =
      Division
      |> where(play_id: ^play_id)
      |> where([d], is_nil(d.parent_id))
      |> order_by(:position)
      |> Repo.all()
      |> Repo.preload([
        :notes,
        entries: :character,
        children:
          from(d in Division, order_by: d.position, preload: [:notes, entries: :character])
      ])

    all_division_ids = collect_division_ids(divisions)

    ec_preload = from(ec in ElementCharacter, order_by: ec.position, preload: :character)

    elements =
      Element
      |> where([e], e.division_id in ^all_division_ids)
      |> where([e], is_nil(e.parent_id))
      |> order_by(:position)
      |> Repo.all()
      |> Repo.preload([
        :notes,
        element_characters: ec_preload,
        children:
          from(e in Element,
            order_by: e.position,
            preload: [
              :notes,
              element_characters: ^ec_preload,
              children:
                ^from(c in Element,
                  order_by: c.position,
                  preload: [:notes, element_characters: ^ec_preload]
                )
            ]
          )
      ])

    elements_by_division = Enum.group_by(elements, & &1.division_id)

    divisions
    |> attach_elements(elements_by_division)
    |> without_variants(Keyword.get(opts, :variants, true))
    |> number_notes()
    |> name_witnesses(play_id)
  end

  @doc """
  A play's divisions as `load_play_content/2` gives them, but holding only the speeches,
  each with its lines and its characters: what `Playcode.Alignment` reads, at a third of
  the cost (no notes, cast lists or stage directions).
  """
  def load_speeches(play_id) do
    divisions =
      Division
      |> where(play_id: ^play_id)
      |> where([d], is_nil(d.parent_id))
      |> order_by(:position)
      |> Repo.all()
      |> Repo.preload(children: from(d in Division, order_by: d.position))

    lines = from(e in Element, order_by: e.position)

    speeches =
      Element
      |> where([e], e.division_id in ^collect_division_ids(divisions))
      |> where([e], is_nil(e.parent_id) and e.type == "speech")
      |> order_by(:position)
      |> Repo.all()
      |> Repo.preload(
        element_characters:
          from(ec in ElementCharacter, order_by: ec.position, preload: :character),
        children: {lines, children: lines}
      )

    attach_elements(divisions, Enum.group_by(speeches, & &1.division_id))
  end

  # A play whose readers do not see its variants (Play.show_variants).
  defp without_variants(divisions, true), do: divisions

  defp without_variants(divisions, false),
    do: update_notes(divisions, &Enum.reject(&1, fn note -> Note.variant?(note) end))

  @doc """
  Replaces all character associations for an element with the given character_ids.
  Position is assigned based on list order (0, 1, 2, ...).
  """
  def set_element_characters(element_id, character_ids) when is_list(character_ids),
    do: set_elements_characters([Repo.get!(Element, element_id)], character_ids)

  @doc "As `set_element_characters/2`, for each of `elements` (of one play), refreshed once."
  def set_elements_characters(elements, character_ids) when is_list(character_ids) do
    with_play(elements, fn play_id ->
      refreshing(play_id, fn -> Enum.each(elements, &put_characters(&1.id, character_ids)) end)
    end)
  end

  defp put_characters(element_id, character_ids) do
    ElementCharacter |> where(element_id: ^element_id) |> Repo.delete_all()

    character_ids
    |> Enum.with_index()
    |> Enum.each(fn {character_id, position} ->
      %ElementCharacter{}
      |> ElementCharacter.changeset(%{
        element_id: element_id,
        character_id: character_id,
        position: position
      })
      |> Repo.insert!()
    end)
  end

  defp collect_division_ids(divisions) do
    Enum.flat_map(divisions, fn div ->
      children = Map.get(div, :children, [])
      children = if is_list(children), do: children, else: []
      [div.id | collect_division_ids(children)]
    end)
  end

  defp attach_elements(divisions, elements_by_division) do
    Enum.map(divisions, fn div ->
      children =
        case div.children do
          %Ecto.Association.NotLoaded{} -> []
          children -> attach_elements(children, elements_by_division)
        end

      elements = Map.get(elements_by_division, div.id, [])
      %{div | children: children, loaded_elements: elements}
    end)
  end

  # Gives each note its `number`, its place in Note.reading_order/1 from 1, the variants
  # numbered apart: readers count the notes, and a variant's number is only its marker's id.
  defp number_notes(divisions) do
    {variants, notes} = divisions |> Note.reading_order() |> Enum.split_with(&Note.variant?/1)

    numbers =
      Map.new(Enum.with_index(notes, 1) ++ Enum.with_index(variants, 1), fn {note, number} ->
        {note.id, number}
      end)

    update_notes(divisions, fn notes -> Enum.map(notes, &%{&1 | number: numbers[&1.id]}) end)
  end

  # Each variant reading's sigla with what they name; the witnesses are read only for a
  # play that has variants.
  defp name_witnesses(divisions, play_id) do
    if divisions |> Note.reading_order() |> Enum.any?(&Note.variant?/1) do
      names = Witnesses.short_names(play_id)
      update_notes(divisions, fn notes -> Enum.map(notes, &Note.name_witnesses(&1, names)) end)
    else
      divisions
    end
  end

  # Each anchor's list of notes, through `fun`.
  defp update_notes(divisions, fun), do: Enum.map(divisions, &update_division_notes(&1, fun))

  defp update_division_notes(division, fun) do
    %{
      division
      | notes: fun.(division.notes),
        loaded_elements: Enum.map(division.loaded_elements, &update_element_notes(&1, fun)),
        children: Enum.map(division.children, &update_division_notes(&1, fun))
    }
  end

  defp update_element_notes(element, fun) do
    children =
      case element.children do
        %Ecto.Association.NotLoaded{} = not_loaded -> not_loaded
        children -> Enum.map(children, &update_element_notes(&1, fun))
      end

    %{element | notes: fun.(element.notes), children: children}
  end
end
