defmodule RiddlerGraphQL.HashTest do
  use ExUnit.Case, async: true

  alias RiddlerGraphQL.Test.FixtureHostSchema
  alias RiddlerGraphQL.Test.Host

  @read """
  query ($id: ID!, $supports: [String!]) {
    journey(id: $id, supports: $supports) {
      __typename
      ... on JourneyScreen { screen { key } hash }
    }
  }
  """

  @presented "{ presentedAnswer { __typename ... on JourneyScreen { hash } } }"

  defp run(document, options) do
    {:ok, result} = Absinthe.run(document, FixtureHostSchema, options)
    result
  end

  defp read(variables) do
    run(@read, variables: variables, context: %{riddler_actor: "P-1001"})
  end

  defp presented(answer), do: run(@presented, context: %{answer: answer})

  # Mutation: `middleware(MapGet, "hash")` replaced by
  # `resolve(fn _answer, _args, _resolution -> {:ok, nil} end)` on
  # :journey_screen in lib/riddler_graphql/types/answer.ex; the field is
  # always null and the row goes red.
  # Mutation: `middleware(MapGet, "digest")` in place of `"hash"`; the field
  # reads a key the answer never carries and the row goes red.
  # Mutation: `middleware(MapGet, "state")` in place of `"hash"`; the field
  # reads `"screen"` and the row goes red.
  test "is the presented answer's hash where the request names a set" do
    supports = ["riddler.screens/2"]
    {:ok, _scope, answer} = Host.present("J-1001")
    {:ok, fitted} = Riddler.Journey.fit(answer, %{"supports" => supports})
    assert hash = fitted["hash"]
    assert hash =~ ~r/\A[0-9a-f]{64}\z/

    assert read(%{"id" => "J-1001", "supports" => supports}) == %{
             data: %{
               "journey" => %{
                 "__typename" => "JourneyScreen",
                 "screen" => %{"key" => "patron_details"},
                 "hash" => hash
               }
             }
           }
  end

  # Mutation: `middleware(MapGet, "state")` in place of `"hash"` on
  # :journey_screen; the field reads `"screen"` and the row goes red, as
  # do the other two rows. The two other mutations leave this row green.
  test "is null where the request names no set" do
    for variables <- [%{"id" => "J-1001"}, %{"id" => "J-1001", "supports" => []}] do
      assert read(variables) == %{
               data: %{
                 "journey" => %{
                   "__typename" => "JourneyScreen",
                   "screen" => %{"key" => "patron_details"},
                   "hash" => nil
                 }
               }
             }
    end
  end

  # Mutation: each of the first row's three; the field reads null, the wrong
  # key or "screen", and the row goes red: on the first assertion for
  # "state", on the second for the other two.
  test "is null for a host answer that carries none, and the host's own where it carries one" do
    {:ok, _scope, answer} = Host.present("J-1001")
    refute Map.has_key?(answer, "hash")

    assert presented(answer) ==
             %{data: %{"presentedAnswer" => %{"__typename" => "JourneyScreen", "hash" => nil}}}

    hash = String.duplicate("0a", 32)

    assert presented(Map.put(answer, "hash", hash)) ==
             %{data: %{"presentedAnswer" => %{"__typename" => "JourneyScreen", "hash" => hash}}}
  end
end
