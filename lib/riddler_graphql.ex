defmodule RiddlerGraphQL do
  @moduledoc """
  Absinthe types and fields for serving Riddler Journeys over GraphQL.

  A host that already runs its own Absinthe schema will import what this
  package defines into that schema, and the types and fields then answer what
  Riddler presents at one step of a Journey. The package never defines a
  schema or an endpoint of its own: the schema, the transport and who may see
  a Journey stay the host's.

  The package depends on `riddler` and `absinthe` only.

  It defines the `RiddlerJSON` scalar (`RiddlerGraphQL.Types.JSON`) and the
  `JourneyAnswer` union of a screen, a waiting and a done state
  (`RiddlerGraphQL.Types.Answer`), which a host brings into its schema with
  `import_types`.

  The root fields are two objects in `RiddlerGraphQL.Types.Journey`:
  `:journey_queries`, the `journey` query, and `:journey_mutations`, the
  `startJourney`, `submitJourney` and `goBack` mutations, each answering a
  `JourneyPayload`. A host imports that module's types beside the finding and
  scope types (`RiddlerGraphQL.Types.Finding`, `RiddlerGraphQL.Types.Scope`),
  then each object into its own root query or root mutation type with
  `import_fields`, next to the fields it already has.
  """
end
