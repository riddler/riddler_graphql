defmodule RiddlerGraphQL.Test.FixtureHostSchema do
  @moduledoc """
  A host's own existing schema, for the tests only.

  It defines a `JSON` scalar, a `Screen` object type and a `Finding` object
  type of its own, as a library's host might, and its own query and mutation
  fields. It imports the package's types beside them, so a package type whose
  name collides with one of the host's stops this schema compiling.

  `presentedAnswer` and `echoRiddlerJson` are the host's own fields too: the
  first answers whatever presented answer the test put in the Absinthe
  context under `:answer`, the second echoes a `RiddlerJSON` value.

  The package's root fields are imported into its query and mutation roots
  with `import_fields`, beside the host's own root fields.
  """

  use Absinthe.Schema

  import_types(RiddlerGraphQL.Types.JSON)
  import_types(RiddlerGraphQL.Types.Answer)
  import_types(RiddlerGraphQL.Types.Finding)
  import_types(RiddlerGraphQL.Types.Scope)
  import_types(RiddlerGraphQL.Types.Journey)

  @desc "The host's own JSON scalar: a JSON document written as a string."
  scalar :json, name: "JSON" do
    serialize(&Function.identity/1)

    parse(fn
      %Absinthe.Blueprint.Input.String{value: value} -> {:ok, value}
      _other -> :error
    end)
  end

  @desc "The host's own screen: a page of its catalogue."
  object :screen do
    field(:name, non_null(:string))
  end

  @desc "The host's own finding: a librarian's note on a patron record."
  object :finding do
    field(:note, non_null(:string))
  end

  query do
    import_fields(:journey_queries)

    field :catalogue_screen, :screen do
      resolve(fn _parent, _args, _resolution -> {:ok, %{name: "new_arrivals"}} end)
    end

    field :catalogue_metadata, :json do
      arg(:value, non_null(:json))
      resolve(fn _parent, %{value: value}, _resolution -> {:ok, value} end)
    end

    field :presented_answer, :journey_answer do
      resolve(fn _parent, _args, %{context: context} -> {:ok, Map.get(context, :answer)} end)
    end

    field :echo_riddler_json, :riddler_json do
      arg(:value, :riddler_json)
      resolve(fn _parent, args, _resolution -> {:ok, Map.get(args, :value)} end)
    end
  end

  mutation do
    import_fields(:journey_mutations)

    field :add_patron_note, :finding do
      arg(:note, non_null(:string))
      resolve(fn _parent, %{note: note}, _resolution -> {:ok, %{note: note}} end)
    end
  end
end
