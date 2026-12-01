defmodule Playcode.Repo.Migrations.SourceRolesAndLanguagesAsCodes do
  @moduledoc """
  A source's editor role and language become codes picked from lists
  (`PlaySource.editor_roles/0`, `languages/0`): "traductor" becomes translator, the language
  names their ISO 639-2 codes, and the template's "LenguajeFuente" no language. Two rows an
  earlier import left with role "canon60" move their editor to `canon60_editor`, as the
  importer now reads such a file.
  """
  use Ecto.Migration

  def up do
    execute "UPDATE play_sources SET editor_role = 'translator' WHERE editor_role = 'traductor'"

    execute """
    UPDATE play_sources
       SET canon60_editor = coalesce(canon60_editor, editor),
           editor = CASE WHEN canon60_editor IS NULL THEN NULL ELSE editor END,
           editor_role = NULL
     WHERE editor_role = 'canon60'
    """

    execute """
    UPDATE play_sources
       SET language = CASE language
             WHEN 'Inglés' THEN 'eng'
             WHEN 'Francés' THEN 'fra'
             WHEN 'Español' THEN 'spa'
             WHEN 'Italiano' THEN 'ita'
             WHEN 'Portugués' THEN 'por'
           END
     WHERE language IN ('Inglés', 'Francés', 'Español', 'Italiano', 'Portugués', 'LenguajeFuente')
    """
  end

  def down, do: :ok
end
