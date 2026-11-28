defmodule RiddlerGraphQL.Types.JSON do
  @moduledoc """
  The `RiddlerJSON` scalar: a JSON value, carried unchanged and coerced in
  neither direction.

  A host imports it into its own schema with
  `import_types RiddlerGraphQL.Types.JSON`. Its Absinthe identifier is
  `:riddler_json`, so it sits beside a host scalar of its own named `JSON`.

  As output, the value a resolver returns is the value the client reads: an
  object, a list, a string, a number, a boolean or null, with nothing parsed,
  stringified or renamed on the way.

  As input, a literal or a variable is read as the JSON value it writes: an
  object's keys stay as the client spelt them, a list inside an object keeps
  its order, and a string stays a string even when it reads as JSON. Absinthe
  hands the scalar an object, a string, a number, a boolean or null at the
  top of an argument, and refuses a list there as an invalid value before the
  scalar is asked. An enum literal, which JSON cannot write, is refused as an
  invalid value too.
  """

  use Absinthe.Schema.Notation

  alias Absinthe.Blueprint.Input

  scalar :riddler_json, name: "RiddlerJSON", open_ended: true do
    description(
      "A JSON value carried unchanged: an object, a list, a string, a number, a boolean or null."
    )

    serialize(&Function.identity/1)
    parse(&__MODULE__.parse_input/1)
  end

  # Reads an input value as the JSON value it writes, or answers `:error`
  # for anything JSON cannot write. Public only because the scalar's `parse`
  # takes a remote capture.
  #
  # Absinthe asks this of a string, a number, a boolean or null at the top of
  # an argument, and of an object; it refuses a list there itself. For an
  # object it keeps only whether this answers `:error`, and builds the
  # object's value from its fields itself, keys as the client spelt them, so
  # an object is only checked here: an enum literal anywhere inside it is
  # refused.
  @doc false
  @spec parse_input(term()) :: {:ok, term()} | :error
  def parse_input(%Input.Null{}), do: {:ok, nil}
  def parse_input(%Input.String{value: value}), do: {:ok, value}
  def parse_input(%Input.Integer{value: value}), do: {:ok, value}
  def parse_input(%Input.Float{value: value}), do: {:ok, value}
  def parse_input(%Input.Boolean{value: value}), do: {:ok, value}

  def parse_input(%Input.Object{} = object),
    do: if(json?(object), do: {:ok, object}, else: :error)

  def parse_input(_not_json), do: :error

  defp json?(%Input.Object{fields: fields}),
    do: Enum.all?(fields, fn %Input.Field{input_value: input} -> json?(input) end)

  defp json?(%Input.List{items: items}), do: Enum.all?(items, &json?/1)
  defp json?(%Input.Value{normalized: normalized}), do: json?(normalized)

  defp json?(%{__struct__: struct})
       when struct in [Input.Null, Input.String, Input.Integer, Input.Float, Input.Boolean],
       do: true

  defp json?(_not_json), do: false
end
