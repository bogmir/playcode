defmodule Playcode.Catalogue.PlaySource do
  @moduledoc """
  A printed source the digital edition was made from, TEI's `<sourceDesc><bibl>`. Most
  corpus files carry the citation as free text in `note`; the structured fields are
  optional. `distributor` is where the digital text came from (`<distributor>`, Canon
  60, Gallica…), "Procedencia" on emothe.uv.es. `origin` works as for `PlayEditor`.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Playcode.Text

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "play_sources" do
    field :title, :string
    field :author, :string
    field :editor, :string
    field :editor_role, :string
    field :canon60_editor, :string
    field :note, :string
    field :publisher, :string
    field :pub_place, :string
    field :pub_date, :string
    field :language, :string
    field :distributor, :string
    field :position, :integer, default: 0
    field :origin, :string, default: "manual"

    belongs_to :play, Playcode.Catalogue.Play

    timestamps(type: :utc_datetime)
  end

  # The words the corpus files and FileMaker wrote before the lists; a placeholder left in
  # a template reads as no language.
  @old_editor_roles %{"traductor" => "translator"}
  @old_languages %{
    "Inglés" => "eng",
    "Francés" => "fra",
    "Español" => "spa",
    "Italiano" => "ita",
    "Portugués" => "por",
    "LenguajeFuente" => nil
  }

  def changeset(source, attrs) do
    source
    |> cast(attrs, [
      :title,
      :author,
      :editor,
      :editor_role,
      :canon60_editor,
      :note,
      :publisher,
      :pub_place,
      :pub_date,
      :language,
      :distributor,
      :position,
      :play_id,
      :origin
    ])
    |> update_change(:distributor, &Text.squeeze/1)
    |> update_change(:editor_role, &Map.get(@old_editor_roles, &1, &1))
    |> update_change(:language, &Map.get(@old_languages, &1, &1))
    |> validate_inclusion(:origin, Playcode.Catalogue.origins())
  end
end
