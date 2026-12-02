defmodule RiddlerGraphQL.Types.JourneyTest do
  use ExUnit.Case, async: true

  alias RiddlerGraphQL.Test.FixtureHostSchema

  @type_ref """
  name kind ofType { name kind ofType { name kind ofType { name kind } } }
  """

  @root_fields_query """
  query ($root: String!) {
    __type(name: $root) {
      fields { name type { #{@type_ref} } args { name type { #{@type_ref} } } }
    }
  }
  """

  @payload_query """
  {
    __type(name: "JourneyPayload") {
      fields { name type { #{@type_ref} } }
    }
  }
  """

  # Mutation: drop `import_fields(:journey_queries)` from
  # test/support/fixture_host_schema.ex; the document no longer validates and
  # the row goes red on its error.
  # Mutation: drop `resolve(&Resolvers.journey/3)` from
  # lib/riddler_graphql/types/journey.ex; the row goes red on `journey`
  # answering null.
  test "one query selects a host field and a package field and answers both" do
    document = """
    {
      catalogueScreen { name }
      journey(id: "J-1001") { ... on JourneyScreen { screen { key } } }
    }
    """

    assert Absinthe.run(document, FixtureHostSchema, context: %{riddler_actor: "P-1001"}) ==
             {:ok,
              %{
                data: %{
                  "catalogueScreen" => %{"name" => "new_arrivals"},
                  "journey" => %{"screen" => %{"key" => "patron_details"}}
                }
              }}
  end

  # Mutation: drop `import_fields(:journey_mutations)` from
  # test/support/fixture_host_schema.ex; the document no longer validates and
  # the row goes red on its error.
  # Mutation: drop `resolve(&Resolvers.go_back/3)` from
  # lib/riddler_graphql/types/journey.ex; the row goes red on `goBack`
  # answering null.
  test "one mutation selects a host field and package fields and answers all of them" do
    document = """
    mutation {
      addPatronNote(note: "Prefers large print") { note }
      startJourney(path: "patron_registration", scope: {kind: "patron", id: "P-1001"}) {
        journey
      }
      submitJourney(journey: "J-1001", screen: "patron_details",
                    outcome: "details_submitted",
                    responses: {reminder_email: "ada@example.com"}) {
        journey
        answer { ... on JourneyWaiting { reason } }
        findings { code }
      }
      goBack(journey: "J-1001", screen: "patron_details") { journey }
    }
    """

    assert Absinthe.run(document, FixtureHostSchema, context: %{riddler_actor: "P-1001"}) ==
             {:ok,
              %{
                data: %{
                  "addPatronNote" => %{"note" => "Prefers large print"},
                  "startJourney" => %{"journey" => "J-1002"},
                  "submitJourney" => %{
                    "journey" => "J-1001",
                    "answer" => %{"reason" => "card_printing"},
                    "findings" => []
                  },
                  "goBack" => %{"journey" => "J-1001"}
                }
              }}
  end

  # Mutation: `arg(:responses, :riddler_json)` in
  # lib/riddler_graphql/types/journey.ex; the row goes red on a submit with no
  # responses answering null instead of an error.
  test "a submit without responses is refused before anything resolves" do
    document = """
    mutation {
      submitJourney(journey: "J-77", screen: "patron_details", outcome: "details_submitted") {
        journey
      }
    }
    """

    assert {:ok, %{errors: [%{message: message}]} = result} =
             Absinthe.run(document, FixtureHostSchema)

    refute Map.has_key?(result, :data)
    assert message =~ ~s(argument "responses")
  end

  # Mutation: `arg(:id, :id)` on `journey` in
  # lib/riddler_graphql/types/journey.ex; the row goes red reading `ID`.
  # Mutation: `arg(:draft, non_null(:riddler_json))` on `journey`; the row
  # goes red reading `RiddlerJSON!` for `draft`.
  # Mutation: `list_of(:string)` for `supports` on `journey`; the row goes
  # red reading `[String]`.
  test "the journey query takes an ID!, a nullable draft and a nullable supports, and answers a nullable JourneyAnswer" do
    assert root_fields("RootQueryType")["journey"] ==
             {"JourneyAnswer",
              %{"id" => "ID!", "draft" => "RiddlerJSON", "supports" => "[String!]"}}
  end

  # Mutation: `arg(:responses, :riddler_json)` in
  # lib/riddler_graphql/types/journey.ex; the row goes red reading
  # `RiddlerJSON` for `responses`.
  # Mutation: drop the `supports` arg from `go_back`; the row goes red on
  # goBack's arguments.
  test "each mutation's arguments, and each answers a nullable JourneyPayload" do
    fields = root_fields("RootMutationType")

    assert fields["startJourney"] ==
             {"JourneyPayload",
              %{"path" => "ID!", "scope" => "JourneyScopeInput!", "supports" => "[String!]"}}

    assert fields["submitJourney"] ==
             {"JourneyPayload",
              %{
                "journey" => "ID!",
                "screen" => "String!",
                "outcome" => "String!",
                "responses" => "RiddlerJSON!",
                "supports" => "[String!]"
              }}

    assert fields["goBack"] ==
             {"JourneyPayload",
              %{"journey" => "ID!", "screen" => "String!", "supports" => "[String!]"}}
  end

  # Mutation: `field :journey, :id` on `:journey_payload` in
  # lib/riddler_graphql/types/journey.ex; the row goes red reading `ID`.
  # Mutation: `list_of(:journey_finding)` for `findings`; the row goes red
  # reading `[JourneyFinding]!`.
  test "the payload is journey ID!, answer JourneyAnswer and findings [JourneyFinding!]!" do
    {:ok, %{data: %{"__type" => %{"fields" => fields}}}} =
      Absinthe.run(@payload_query, FixtureHostSchema)

    assert Map.new(fields, &{&1["name"], render(&1["type"])}) == %{
             "journey" => "ID!",
             "answer" => "JourneyAnswer",
             "findings" => "[JourneyFinding!]!"
           }
  end

  defp root_fields(root) do
    {:ok, %{data: %{"__type" => %{"fields" => fields}}}} =
      Absinthe.run(@root_fields_query, FixtureHostSchema, variables: %{"root" => root})

    Map.new(fields, fn field ->
      args = Map.new(field["args"], &{&1["name"], render(&1["type"])})
      {field["name"], {render(field["type"]), args}}
    end)
  end

  defp render(%{"kind" => "NON_NULL", "ofType" => type}), do: render(type) <> "!"
  defp render(%{"kind" => "LIST", "ofType" => type}), do: "[" <> render(type) <> "]"
  defp render(%{"name" => name}), do: name
end
