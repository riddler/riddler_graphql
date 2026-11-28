defmodule RiddlerGraphQL.Types.Finding do
  @moduledoc """
  The `JourneyFinding` object: one reason riddler refused something, typed.

  A finding has the six keys riddler's finding schema requires, each in
  GraphQL's spelling:

  | Finding key | Field | Type |
  |---|---|---|
  | `code` | `code` | `String!` |
  | `message` | `message` | `String!` |
  | `field` | `field` | `String`, null where riddler's is null |
  | `element_key` | `elementKey` | `String`, null where riddler's is null |
  | `position` | `position` | `JourneyPosition`, null where riddler's is null |
  | `author_message` | `authorMessage` | `String`, null where riddler's is null |

  `JourneyPosition` is a place in some source text, a `line` and a `column`,
  both `Int!` and both one-based; the unit a column counts is the one the
  `Riddler.Finding` documentation names for the finding's code.

  Each field reads a `Riddler.Finding` struct or its data form, the map of
  string keys riddler's finding schema describes, whichever the resolver
  that answers the finding hands it. A host imports the types with
  `import_types RiddlerGraphQL.Types.Finding`.
  """

  use Absinthe.Schema.Notation

  object :journey_finding do
    field :code, non_null(:string), resolve: key(:code)
    field :message, non_null(:string), resolve: key(:message)
    field :field, :string, resolve: key(:field)
    field :element_key, :string, resolve: key(:element_key)
    field :position, :journey_position, resolve: key(:position)
    field :author_message, :string, resolve: key(:author_message)
  end

  object :journey_position do
    field :line, non_null(:integer), resolve: key(:line)
    field :column, non_null(:integer), resolve: key(:column)
  end

  # A resolver reading one key of a finding or of its position: the atom key
  # of a `Riddler.Finding` struct or of the position map it carries, or the
  # string key of the data form, which spells every key as its atom's name.
  defp key(name) do
    string = Atom.to_string(name)

    fn parent, _args, _resolution ->
      {:ok, Map.get(parent, name, Map.get(parent, string))}
    end
  end
end
