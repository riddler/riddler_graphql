defmodule RiddlerGraphQL.Types.JSONTest do
  use ExUnit.Case, async: true

  alias Absinthe.Blueprint.Input
  alias RiddlerGraphQL.Test.FixtureHostSchema
  alias RiddlerGraphQL.Types.JSON

  @values [
    {"an object",
     %{
       "reminder_email" => "ada@example.com",
       "branch" => %{"code" => "B-12", "open_weekends" => true}
     }},
    {"a list", ["patron", 7, 2.5, false, nil, %{"card" => "EXAMPLE-CARD-0001"}]},
    {"a string", "Get your library card"},
    {"a string that reads as JSON", ~s({"card_number": "EXAMPLE-CARD-0001"})},
    {"an integer", 5000},
    {"a float", 2.5},
    {"a boolean", true},
    {"null", nil}
  ]

  defp run(document, opts \\ []) do
    {:ok, result} = Absinthe.run(document, FixtureHostSchema, opts)
    result
  end

  describe "as output" do
    # Mutation: `serialize(fn value -> to_string(inspect(value)) end)` in place
    # of the identity; every row goes red on the value it reads back.
    for {name, value} <- @values do
      test "carries #{name} unchanged" do
        answer = %{"state" => "done", "result" => unquote(Macro.escape(value))}

        assert run("{ presentedAnswer { ... on JourneyDone { result } } }",
                 context: %{answer: answer}
               ) === %{data: %{"presentedAnswer" => %{"result" => unquote(Macro.escape(value))}}}
      end
    end
  end

  # Absinthe 1.12 hands an open-ended scalar an object at the top of an
  # argument but refuses a list there before the scalar is asked, so a list
  # crosses as input only inside an object.
  @input_values Enum.reject(@values, fn {name, _value} -> name == "a list" end) ++
                  [
                    {"a list inside an object",
                     %{"shelves" => ["patron", 7, 2.5, false, nil, %{"card" => "C-1"}]}}
                  ]

  describe "as an input variable" do
    # Mutation: `parse_input(%Input.String{value: value})` answers
    # `{:ok, String.upcase(value)}`; the string rows go red.
    for {name, value} <- @input_values do
      test "reads #{name} unchanged" do
        assert run("query ($value: RiddlerJSON) { echoRiddlerJson(value: $value) }",
                 variables: %{"value" => unquote(Macro.escape(value))}
               ) === %{data: %{"echoRiddlerJson" => unquote(Macro.escape(value))}}
      end
    end
  end

  describe "as an input literal" do
    # Absinthe builds an object's value from its fields, so no mutation of
    # lib/ reaches the keys. Mutation: drop `Input.Float` from the `json?/1`
    # guard; the row goes red on the refused `rating: 4.5`.
    test "reads an object with its keys as the client spelt them" do
      assert run("""
             {
               echoRiddlerJson(value: {
                 reminder_email: "ada@example.com",
                 branch: {code: "B-12", open_weekends: true, rating: 4.5},
                 shelves: [1, "two", null, false]
               })
             }
             """) == %{
               data: %{
                 "echoRiddlerJson" => %{
                   "reminder_email" => "ada@example.com",
                   "branch" => %{"code" => "B-12", "open_weekends" => true, "rating" => 4.5},
                   "shelves" => [1, "two", nil, false]
                 }
               }
             }
    end

    # Absinthe builds a list's value from its items, so no mutation of lib/
    # reaches the order. Mutation: the `%Input.List{}` clause of `json?/1`
    # answers `false`; the row goes red on the refused list.
    test "reads a list inside an object in order" do
      assert run(~s<{ echoRiddlerJson(value: {shelves: ["patron", 7, 2.5, true, null]}) }>) ==
               %{data: %{"echoRiddlerJson" => %{"shelves" => ["patron", 7, 2.5, true, nil]}}}
    end

    # Pins Absinthe's refusal, not package code: no mutation of lib/ reaches
    # it, since the scalar is never asked.
    test "a list at the top of the argument is refused, as a literal or a variable" do
      assert %{errors: [%{message: literal}]} =
               run(~s<{ echoRiddlerJson(value: ["patron", 7]) }>)

      assert literal =~ ~s(Argument "value" has invalid value)

      assert %{errors: [%{message: variable}]} =
               run("query ($value: RiddlerJSON) { echoRiddlerJson(value: $value) }",
                 variables: %{"value" => ["patron", 7]}
               )

      assert variable =~ ~s(Argument "value" has invalid value $value)
    end

    # Mutation: a `parse_input/1` clause for a string starting with "{"
    # answers it wrapped in a map; the row goes red on the map.
    test "reads a string that reads as JSON as a string" do
      assert run(~S|{ echoRiddlerJson(value: "{\"card\": 1}") }|) ==
               %{data: %{"echoRiddlerJson" => ~s({"card": 1})}}
    end

    # Mutation: the `%Input.Integer{}` clause answers `{:ok, value * 1.0}`;
    # the row goes red on 5000.0, compared strictly.
    test "reads numbers, booleans and null unchanged" do
      assert run(
               "{ a: echoRiddlerJson(value: 5000) b: echoRiddlerJson(value: false) c: echoRiddlerJson(value: null) }"
             ) ===
               %{data: %{"a" => 5000, "b" => false, "c" => nil}}
    end

    # Mutation: the `json?/1` catch-all answers `true`; the enum literal is
    # then carried as its name and every row goes red.
    test "refuses an enum literal, which JSON cannot write, anywhere inside an object" do
      for document <- [
            "{ echoRiddlerJson(value: {status: ON_LOAN}) }",
            "{ echoRiddlerJson(value: {branch: {status: ON_LOAN}}) }"
          ] do
        assert %{errors: [%{message: message}]} = run(document)
        assert message =~ ~s(Argument "value" has invalid value)
      end
    end

    # Mutation: the `%Input.List{}` clause of `json?/1` answers `true`; the
    # enum literal inside the list is then carried and the row goes red.
    test "refuses an enum literal inside a list inside an object" do
      assert %{errors: [%{message: message}]} =
               run("{ echoRiddlerJson(value: {shelves: [1, ON_LOAN]}) }")

      assert message =~ ~s(Argument "value" has invalid value)
    end
  end

  describe "parse_input/1" do
    # Mutation: the catch-all answers `{:ok, nil}`; the row goes red.
    test "answers :error for an input JSON cannot write" do
      enum = %Input.Enum{value: "ON_LOAN", source_location: nil}
      assert JSON.parse_input(enum) == :error
    end
  end
end
