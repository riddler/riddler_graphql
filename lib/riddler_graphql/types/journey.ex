defmodule RiddlerGraphQL.Types.Journey do
  @moduledoc """
  The root fields a host adds to its own schema: `JourneyQueries`, the query
  fields, and `JourneyMutations`, the mutation fields, with `JourneyPayload`,
  what each mutation answers.

  A host imports this module's types beside the types they use, then the two
  objects' fields into the root query and root mutation types it already has,
  next to its own fields:

      import_types RiddlerGraphQL.Types.JSON
      import_types RiddlerGraphQL.Types.Answer
      import_types RiddlerGraphQL.Types.Finding
      import_types RiddlerGraphQL.Types.Scope
      import_types RiddlerGraphQL.Types.Journey

      query do
        import_fields :journey_queries
      end

      mutation do
        import_fields :journey_mutations
      end

  | Root field | Arguments | Answers |
  |---|---|---|
  | `journey` | `id: ID!`, `draft: RiddlerJSON`, `supports: [String!]` | `JourneyAnswer` |
  | `startJourney` | `path: ID!`, `scope: JourneyScopeInput!`, `supports: [String!]` | `JourneyPayload` |
  | `submitJourney` | `journey: ID!`, `screen: String!`, `outcome: String!`, `responses: RiddlerJSON!`, `supports: [String!]` | `JourneyPayload` |
  | `goBack` | `journey: ID!`, `screen: String!`, `supports: [String!]` | `JourneyPayload` |

  `JourneyPayload` has three fields: `journey: ID!`, the host's name for the
  Journey; `answer: JourneyAnswer`, null when the payload answers findings;
  and `findings: [JourneyFinding!]!`, empty when the host takes the mutation.

  `supports`, on each of the four, names the sets of element types the
  client draws, such as `"riddler.screens/2"`, and the answer is fitted to
  them as `Riddler.Journey.present/3` fits a screen: as is, with each
  `group` and `row` the sets do not hold replaced by its children, or a
  `JourneyWaiting` whose `reason` is `unsupported_elements`. A null or empty
  `supports` names no set, which riddler reads as `riddler.screens/1`, and
  the field answers what it answered before the argument existed. Where the
  host module exports `Riddler.Journey.Host`'s optional `present/2`, every
  answer the field hands on is what that callback answers for the names
  sent, the screen a draft starts from and where the Journey is after a
  mutation included, and the host fits it. Where it does not, the field
  fits the answers of `present/1`, of the mutation's callback and of the
  draft function with `Riddler.Journey.fit/2`, for a client that named a
  set.
  """

  use Absinthe.Schema.Notation

  alias RiddlerGraphQL.Resolvers

  @supports "The names of the sets of element types the client draws, such as `riddler.screens/2`; the answer is fitted to them. Null or empty names no set, read as `riddler.screens/1`."

  object :journey_queries do
    field :journey, :journey_answer do
      description(
        "Where the Journey named `id` is; with `draft`, its screen presented again against the draft."
      )

      arg(:id, non_null(:id))

      arg(:draft, :riddler_json,
        description:
          "The visitor's unsent responses on the screen drawn, as an object keyed by element key. It steps nothing and stores nothing; a secret question's response is dropped from it before the host sees it."
      )

      arg(:supports, list_of(non_null(:string)), description: @supports)
      resolve(&Resolvers.journey/3)
    end
  end

  object :journey_mutations do
    field :start_journey, :journey_payload do
      description("Starts a Journey of the Path named `path`, under the scope the client names.")
      arg(:path, non_null(:id))
      arg(:scope, non_null(:journey_scope_input))
      arg(:supports, list_of(non_null(:string)), description: @supports)
      resolve(&Resolvers.start_journey/3)
    end

    field :submit_journey, :journey_payload do
      description("Submits the screen `screen` of a Journey with an outcome and its responses.")
      arg(:journey, non_null(:id))
      arg(:screen, non_null(:string))
      arg(:outcome, non_null(:string))
      arg(:responses, non_null(:riddler_json))
      arg(:supports, list_of(non_null(:string)), description: @supports)
      resolve(&Resolvers.submit_journey/3)
    end

    field :go_back, :journey_payload do
      description("Asks to go back from the screen `screen` of a Journey.")
      arg(:journey, non_null(:id))
      arg(:screen, non_null(:string))
      arg(:supports, list_of(non_null(:string)), description: @supports)
      resolve(&Resolvers.go_back/3)
    end
  end

  object :journey_payload do
    description("What a Journey mutation answers.")

    field :journey, non_null(:id) do
      description("The host's name for the Journey.")
    end

    field :answer, :journey_answer do
      description("Where the Journey is now; null when the payload answers findings.")
    end

    field :findings, non_null(list_of(non_null(:journey_finding))) do
      description("Why the mutation was refused; empty when the host took it.")
    end
  end
end
