defmodule Playcode.Import.SyllablesTest do
  @moduledoc "A verse line's metrical syllables in Spanish, French and English."
  use ExUnit.Case, async: true

  alias Playcode.Import.Syllables

  @lines [
    {"es", "En un lugar de la Mancha", 8},
    {"es", "y yo soy el que te adora", 8},
    {"es", "¿qué quieres, mi corazón?", 8},
    {"es", "Romped las cárceles, hombres", 8},
    {"es", "que corriste parejas con el viento", 11},
    {"es", "Hipogrifo violento", 7},
    {"fr", "Rome, l'unique objet de mon ressentiment", 12},
    {"fr", "Le lion terrassé par la main d'un héros", 12},
    {"fr", "Et la haine et l'amour", 6},
    {"fr", "une haine", 3},
    {"fr", "une heure", 2},
    {"fr", "Ils aiment", 2},
    {"en", "Shall I compare thee to a summer's day", 10},
    {"en", "Who would have thought the old man to have had", 10},
    {"en", "The curfew tolls the knell of parting day", 10},
    {"en", "I lov'd and wander'd", 5},
    {"en", "And fixed his head upon our battlements", 10},
    {"en", "But soft, what light through yonder window breaks", 10}
  ]

  test "counts a line as the verse sounds it: synalepha, stress, mute e, dieresis" do
    for {language, line, syllables} <- @lines do
      assert {line, Syllables.count(line, language)} == {line, syllables}
    end
  end

  test "has no count for a language it cannot measure" do
    assert Syllables.count("Nel mezzo del cammin di nostra vita", "it") == nil
  end
end
