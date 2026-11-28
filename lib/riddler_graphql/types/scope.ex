defmodule RiddlerGraphQL.Types.Scope do
  @moduledoc """
  The scope a Journey runs under, as GraphQL carries it: `JourneyScopeInput`,
  the scope a client names, and `JourneyScope`, the scope a Journey answers.

  Both have the two strings of a `Riddler.Journey.Scope`, `kind` and `id`,
  each `String!`. GraphQL checks only that both are strings; the scope itself
  is checked by `Riddler.Journey.Scope.new/2`, through `to_scope/1`, which
  answers `{:error, :invalid_scope}` for a scope that function refuses (an
  empty kind or id).

  `JourneyScope` reads a `Riddler.Journey.Scope` struct or its data form, the
  map of `"kind"` and `"id"` that `Riddler.Journey.Scope.to_data/1` gives. A
  host imports the types with `import_types RiddlerGraphQL.Types.Scope`.
  """

  use Absinthe.Schema.Notation

  alias Riddler.Journey.Scope

  input_object :journey_scope_input do
    field :kind, non_null(:string)
    field :id, non_null(:string)
  end

  object :journey_scope do
    field :kind, non_null(:string), resolve: key(:kind)
    field :id, non_null(:string), resolve: key(:id)
  end

  @doc """
  The `Riddler.Journey.Scope` a `JourneyScopeInput` argument names.

  Takes the argument as Absinthe hands it to a resolver, a map of `:kind`
  and `:id`, and answers what `Riddler.Journey.Scope.new/2` answers for the
  two: `{:ok, scope}`, or `{:error, :invalid_scope}` for a scope it refuses.
  A value that is not that map answers `{:error, :invalid_scope}` too.

      iex> RiddlerGraphQL.Types.Scope.to_scope(%{kind: "patron", id: "P-1001"})
      {:ok, %Riddler.Journey.Scope{kind: "patron", id: "P-1001"}}

      iex> RiddlerGraphQL.Types.Scope.to_scope(%{kind: "branch", id: ""})
      {:error, :invalid_scope}
  """
  @spec to_scope(term()) :: {:ok, Scope.t()} | {:error, :invalid_scope}
  def to_scope(%{kind: kind, id: id}), do: Scope.new(kind, id)
  def to_scope(_input), do: {:error, :invalid_scope}

  # A resolver reading one key of a scope: the atom key of the struct or the
  # string key of its data form.
  defp key(name) do
    string = Atom.to_string(name)

    fn parent, _args, _resolution ->
      {:ok, Map.get(parent, name, Map.get(parent, string))}
    end
  end
end
