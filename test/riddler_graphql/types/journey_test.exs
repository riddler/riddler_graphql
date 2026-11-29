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
  # the row goes red on its error. (`journey` answers null with no error: no
  # resolver is wired to a host yet.)
  test "one query selects a host field and a package field and answers both" do
    document = """
    {
      catalogueScreen { name }
      journey(id: "J-77") { ... on JourneyScreen { screen { key } } }
    }
    """

    assert Absinthe.run(document, FixtureHostSchema) ==
             {:ok, %{data: %{"catalogueScreen" => %{"name" => "new_arrivals"}, "journey" => nil}}}
  end

  # Mutation: drop `import_fields(:journey_mutations)` from
  # test/support/fixture_host_schema.ex; the document no longer validates and
  # the row goes red on its error.
  test "one mutation selects a host field and package fields and answers all of them" do
    document = """
    mutation {
      addPatronNote(note: "Prefers large print") { note }
      startJourney(path: "patron_registration", scope: {kind: "patron", id: "P-1001"}) {
        journey
      }
      submitJourney(journey: "J-77", screen: "patron_details",
                    outcome: "details_submitted",
                    responses: {reminder_email: "ada@example.com"}) {
        journey
        answer { ... on JourneyWaiting { reason } }
        findings { code }
      }
      goBack(journey: "J-77", screen: "patron_details") { journey }
    }
    """

    assert Absinthe.run(document, FixtureHostSchema) ==
             {:ok,
              %{
                data: %{
                  "addPatronNote" => %{"note" => "Prefers large print"},
                  "startJourney" => nil,
                  "submitJourney" => nil,
                  "goBack" => nil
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
  test "the journey query takes an ID! and answers a nullable JourneyAnswer" do
    assert root_fields("RootQueryType")["journey"] ==
             {"JourneyAnswer", %{"id" => "ID!"}}
  end

  # Mutation: `arg(:responses, :riddler_json)` in
  # lib/riddler_graphql/types/journey.ex; the row goes red reading
  # `RiddlerJSON` for `responses`.
  test "each mutation's arguments, and each answers a nullable JourneyPayload" do
    fields = root_fields("RootMutationType")

    assert fields["startJourney"] ==
             {"JourneyPayload", %{"path" => "ID!", "scope" => "JourneyScopeInput!"}}

    assert fields["submitJourney"] ==
             {"JourneyPayload",
              %{
                "journey" => "ID!",
                "screen" => "String!",
                "outcome" => "String!",
                "responses" => "RiddlerJSON!"
              }}

    assert fields["goBack"] ==
             {"JourneyPayload", %{"journey" => "ID!", "screen" => "String!"}}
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
