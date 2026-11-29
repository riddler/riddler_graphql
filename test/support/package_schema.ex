defmodule RiddlerGraphQL.Test.PackageSchema do
  @moduledoc """
  A schema of the package's types and fields and nothing else, for the
  committed schema file and its drift check only.

  It imports every type module the package ships and the package's root
  fields into its query and mutation roots, and adds no type or field of its
  own, so the schema definition language Absinthe prints from it names no
  host type. Absinthe prints only the types the roots reach.

  It lives under `test/support/` and is compiled in the test environment
  alone (`elixirc_paths/1` in `mix.exs`), so it never ships in the package.
  The committed file is regenerated with:

      MIX_ENV=test mix absinthe.schema.sdl --schema RiddlerGraphQL.Test.PackageSchema priv/riddler_graphql.graphql
  """

  use Absinthe.Schema

  import_types(RiddlerGraphQL.Types.JSON)
  import_types(RiddlerGraphQL.Types.Answer)
  import_types(RiddlerGraphQL.Types.Finding)
  import_types(RiddlerGraphQL.Types.Scope)
  import_types(RiddlerGraphQL.Types.Journey)

  query do
    import_fields(:journey_queries)
  end

  mutation do
    import_fields(:journey_mutations)
  end
end
