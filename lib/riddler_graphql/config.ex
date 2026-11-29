defmodule RiddlerGraphQL.Config do
  @moduledoc false

  # The check the package's configuration goes through where it is read, at
  # compile time, in the build of the host that depends on the package. A
  # host module or an access module left unconfigured is the host's wiring
  # defect: it stops that build with a message naming the key, and is never
  # an answer a visitor sees.

  @doc false
  @spec module!(atom(), term()) :: module()
  def module!(_key, module) when is_atom(module) and module not in [nil, true, false],
    do: module

  def module!(key, _missing) do
    raise ArgumentError,
          "riddler_graphql has no #{inspect(key)} module configured; " <>
            "name it with `config :riddler_graphql, #{key}: MyApp.SomeModule`"
  end
end
