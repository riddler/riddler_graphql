defmodule RiddlerGraphQL.FixtureHostSchemaTest do
  use ExUnit.Case, async: true

  alias RiddlerGraphQL.Test.FixtureHostSchema

  # The host's own type names, and Absinthe's and GraphQL's built-ins: every
  # other type in the fixture schema is one the package added.
  @host_types ~w(JSON Screen Finding RootQueryType RootMutationType)
  @built_ins ~w(String Int Float Boolean ID)

  # Mutation: rename `:journey_screen_info` to `:screen` in
  # lib/riddler_graphql/types/answer.ex; the fixture host schema then fails to
  # compile in test_helper.exs and this test goes red on its error.
  test "the fixture host schema compiles beside its own JSON, Screen and Finding" do
    assert :persistent_term.get({RiddlerGraphQL.Test, :fixture_compile}) == :ok
  end

  # Mutation: `serialize(&inspect/1)` for RiddlerJSON in
  # lib/riddler_graphql/types/json.ex; the row goes red on echoRiddlerJson.
  test "answers through its own fields and its own JSON scalar unchanged" do
    document = """
    query ($metadata: JSON!) {
      catalogueScreen { name }
      catalogueMetadata(value: $metadata)
      echoRiddlerJson(value: {shelf: "new_arrivals"})
    }
    """

    assert Absinthe.run(document, FixtureHostSchema,
             variables: %{"metadata" => ~s({"shelf": "new_arrivals"})}
           ) ==
             {:ok,
              %{
                data: %{
                  "catalogueScreen" => %{"name" => "new_arrivals"},
                  "catalogueMetadata" => ~s({"shelf": "new_arrivals"}),
                  "echoRiddlerJson" => %{"shelf" => "new_arrivals"}
                }
              }}

    assert Absinthe.run(
             ~s[mutation { addPatronNote(note: "Prefers large print") { note } }],
             FixtureHostSchema
           ) ==
             {:ok, %{data: %{"addPatronNote" => %{"note" => "Prefers large print"}}}}
  end

  # Mutation: `object :journey_moves, name: "Moves"` in
  # lib/riddler_graphql/types/answer.ex; the row goes red naming `Moves`.
  # Mutation: `object :journey_payload, name: "Payload"` in
  # lib/riddler_graphql/types/journey.ex; the row goes red naming `Payload`.
  test "every type the package adds is named Journey..., and its one scalar is RiddlerJSON" do
    {:ok, %{data: %{"__schema" => %{"types" => types}}}} =
      Absinthe.run("{ __schema { types { name } } }", FixtureHostSchema)

    added =
      types
      |> Enum.map(& &1["name"])
      |> Enum.reject(&(String.starts_with?(&1, "__") or &1 in @host_types or &1 in @built_ins))

    assert "RiddlerJSON" in added
    assert "JourneyAnswer" in added
    assert "JourneyPayload" in added
    assert "JourneyFinding" in added
    assert "JourneyScopeInput" in added
    assert Enum.reject(added, &(&1 == "RiddlerJSON" or String.starts_with?(&1, "Journey"))) == []
  end
end
