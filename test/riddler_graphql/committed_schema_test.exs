defmodule RiddlerGraphQL.CommittedSchemaTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Absinthe.Schema.Sdl
  alias RiddlerGraphQL.Test.PackageSchema

  @committed Path.expand("../../priv/riddler_graphql.graphql", __DIR__)
  @regenerate "MIX_ENV=test mix absinthe.schema.sdl --schema RiddlerGraphQL.Test.PackageSchema priv/riddler_graphql.graphql"

  # The host's own type names in the fixture host schema: none may reach the
  # committed file.
  @host_types ~w(JSON Screen Finding)

  defp generated do
    {:ok, sdl} = Sdl.generate_schema(%Sdl.Options{schema: PackageSchema})
    sdl
  end

  # Mutation: `outcome: String!` becomes `outcome: String` on submitJourney in
  # priv/riddler_graphql.graphql; the committed file and the generated text
  # differ and the test goes red.
  # Mutation: `field :step, :integer` (non_null dropped) on :journey_progress
  # in lib/riddler_graphql/types/answer.ex; the generated text prints
  # `step: Int` and the test goes red.
  test "the committed schema file is the schema the package's types print" do
    assert File.read!(@committed) == generated(),
           "priv/riddler_graphql.graphql differs from the package's types; regenerate it with\n\n    #{@regenerate}\n"
  end

  # Mutation: append `scalar JSON` to priv/riddler_graphql.graphql; the row
  # goes red naming `JSON`.
  test "the committed schema file names no host type" do
    names =
      ~r/^(?:type|input|union|scalar|enum|interface)\s+(\w+)/m
      |> Regex.scan(File.read!(@committed), capture: :all_but_first)
      |> List.flatten()

    assert names != []
    assert Enum.filter(names, &(&1 in @host_types)) == []
  end
end
