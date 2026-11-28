defmodule RiddlerGraphQL.Types.AnswerTest do
  use ExUnit.Case, async: true

  alias Riddler.Journey
  alias RiddlerGraphQL.Test.FixtureHostSchema

  @document Riddler.Screens.Document.admit(%{
              "schema_version" => 2,
              "id" => "patron_registration",
              "screens" => [
                %{
                  "key" => "patron_details",
                  "title" => "Get your library card",
                  "elements" => [
                    %{
                      "type" => "text",
                      "key" => "welcome_back",
                      "condition" => "context.returning == 'yes'",
                      "text" => "Welcome back."
                    },
                    %{
                      "type" => "text_question",
                      "key" => "reminder_email",
                      "label" => "Email for due-date reminders"
                    },
                    %{
                      "type" => "button",
                      "key" => "details_next",
                      "label" => "Continue",
                      "outcome" => "details_submitted"
                    }
                  ]
                },
                %{
                  "key" => "card_pickup",
                  "elements" => [
                    %{"type" => "text", "key" => "pickup", "text" => "Collect your card."}
                  ]
                }
              ]
            })

  @answer_query """
  {
    presentedAnswer {
      __typename
      ... on JourneyScreen {
        screen { key title }
        elements
        moves { outcomes back }
        progress { step of }
      }
      ... on JourneyWaiting { reason retryAfterMs }
      ... on JourneyDone { result }
    }
  }
  """

  defp answer(status, root \\ %{}) do
    {:ok, answer} = Journey.present(@document, status, root)
    answer
  end

  defp run(answer) do
    {:ok, result} = Absinthe.run(@answer_query, FixtureHostSchema, context: %{answer: answer})
    result
  end

  describe "a screen answer" do
    # Mutation: `resolve_type` answers `:journey_waiting` for "screen"; the
    # row goes red on the typename and the screen's fields.
    test "resolves to JourneyScreen with its screen, elements, moves and progress" do
      presented =
        answer(
          {:screen, "patron_details", %{"back" => true, "progress" => %{"step" => 1, "of" => 3}}}
        )

      assert %{"state" => "screen", "screen" => %{"diagnostics" => _}} = presented

      assert run(presented) == %{
               data: %{
                 "presentedAnswer" => %{
                   "__typename" => "JourneyScreen",
                   "screen" => %{"key" => "patron_details", "title" => "Get your library card"},
                   "elements" => [
                     %{
                       "type" => "text_question",
                       "key" => "reminder_email",
                       "label" => "Email for due-date reminders"
                     },
                     %{
                       "type" => "button",
                       "key" => "details_next",
                       "label" => "Continue",
                       "outcome" => "details_submitted"
                     }
                   ],
                   "moves" => %{"outcomes" => ["details_submitted"], "back" => true},
                   "progress" => %{"step" => 1, "of" => 3}
                 }
               }
             }
    end

    # Mutation: `title` reads `"key"` in place of `"title"`; the row goes red
    # on "card_pickup" where null is expected.
    test "answers a null title and a null progress where the answer carries none" do
      assert %{data: %{"presentedAnswer" => screen}} = run(answer({:screen, "card_pickup"}))

      assert %{
               "screen" => %{"key" => "card_pickup", "title" => nil},
               "progress" => nil,
               "moves" => %{"outcomes" => [], "back" => false}
             } = screen
    end
  end

  describe "a waiting answer" do
    # Mutation: `retry_after_ms` reads the atom key `:retry_after_ms`; the row
    # goes red on null where 5000 is expected.
    test "resolves to JourneyWaiting with its reason and retryAfterMs" do
      presented =
        answer({:waiting, %{"reason" => "card_number_pending", "retry_after_ms" => 5000}})

      assert run(presented) == %{
               data: %{
                 "presentedAnswer" => %{
                   "__typename" => "JourneyWaiting",
                   "reason" => "card_number_pending",
                   "retryAfterMs" => 5000
                 }
               }
             }
    end

    # Mutation: `reason` declared `non_null(:string)`; the row goes red on
    # the error a null non-null field answers.
    test "answers a null reason and retryAfterMs where the answer carries none" do
      assert run(answer(:waiting)) == %{
               data: %{
                 "presentedAnswer" => %{
                   "__typename" => "JourneyWaiting",
                   "reason" => nil,
                   "retryAfterMs" => nil
                 }
               }
             }
    end
  end

  describe "a done answer" do
    # Mutation: `resolve_type` answers `nil` for "done"; the row goes red on
    # the error an unresolved union answers.
    test "resolves to JourneyDone with its result" do
      presented = answer({:done, %{"card_number" => "EXAMPLE-CARD-0001"}})

      assert run(presented) == %{
               data: %{
                 "presentedAnswer" => %{
                   "__typename" => "JourneyDone",
                   "result" => %{"card_number" => "EXAMPLE-CARD-0001"}
                 }
               }
             }
    end

    # Mutation: `result` declared `non_null(:riddler_json)`; the row goes red
    # on the error a null non-null field answers.
    test "answers a null result where the answer carries none" do
      assert run(answer(:done)) == %{
               data: %{"presentedAnswer" => %{"__typename" => "JourneyDone", "result" => nil}}
             }
    end
  end

  describe "a screen answer missing its elements" do
    # Mutation: `elements` answers `{:ok, []}` where the answer carries none;
    # the row goes red on the list it then answers.
    test "answers an error on the field, never a raise" do
      malformed = %{
        "state" => "screen",
        "screen" => %{"key" => "patron_details", "title" => nil},
        "moves" => %{"outcomes" => [], "back" => false}
      }

      assert %{data: %{"presentedAnswer" => nil}, errors: [%{path: path}]} = run(malformed)
      assert path == ["presentedAnswer", "elements"]
    end
  end

  describe "an answer whose state is none of the three" do
    # Mutation: the `resolve_type` catch-all answers `:journey_done`; the row
    # goes red on the typename and result it then answers.
    test "resolves to no member, so no member's field is answered" do
      assert run(%{"state" => "paused"}) == %{data: %{"presentedAnswer" => %{}}}
    end
  end

  describe "the resolution diagnostics" do
    # Mutation: a `field :diagnostics, :riddler_json` on
    # `:journey_screen_info`; the row goes red naming that type.
    test "are on no package type" do
      types = [
        "JourneyScreen",
        "JourneyScreenInfo",
        "JourneyMoves",
        "JourneyProgress",
        "JourneyWaiting",
        "JourneyDone"
      ]

      for type <- types do
        {:ok, %{data: %{"__type" => %{"fields" => fields}}}} =
          Absinthe.run(~s[{ __type(name: "#{type}") { fields { name } } }], FixtureHostSchema)

        names = Enum.map(fields, & &1["name"])
        assert names != [], "#{type} is in the schema"
        refute Enum.any?(names, &(&1 =~ ~r/diagnostic/i)), "#{type} carries #{inspect(names)}"
      end
    end
  end

  describe "the nullability" do
    # Mutation: `elements` declared `:riddler_json` (nullable); the row goes
    # red on the elements field's kind.
    test "matches the presented answer: elements never null, title and progress nullable" do
      kinds = fn type ->
        {:ok, %{data: %{"__type" => %{"fields" => fields}}}} =
          Absinthe.run(
            ~s[{ __type(name: "#{type}") { fields { name type { kind name ofType { kind name } } } } }],
            FixtureHostSchema
          )

        Map.new(fields, &{&1["name"], &1["type"]})
      end

      assert %{
               "screen" => %{"kind" => "NON_NULL", "ofType" => %{"name" => "JourneyScreenInfo"}},
               "elements" => %{"kind" => "NON_NULL", "ofType" => %{"name" => "RiddlerJSON"}},
               "moves" => %{"kind" => "NON_NULL", "ofType" => %{"name" => "JourneyMoves"}},
               "progress" => %{"kind" => "OBJECT", "name" => "JourneyProgress"}
             } = kinds.("JourneyScreen")

      assert %{
               "key" => %{"kind" => "NON_NULL"},
               "title" => %{"kind" => "SCALAR", "name" => "String"}
             } = kinds.("JourneyScreenInfo")

      assert %{
               "reason" => %{"kind" => "SCALAR", "name" => "String"},
               "retryAfterMs" => %{"kind" => "SCALAR", "name" => "Int"}
             } = kinds.("JourneyWaiting")

      assert %{"result" => %{"kind" => "SCALAR", "name" => "RiddlerJSON"}} =
               kinds.("JourneyDone")

      assert %{
               "outcomes" => %{"kind" => "NON_NULL", "ofType" => %{"kind" => "LIST"}},
               "back" => %{"kind" => "NON_NULL", "ofType" => %{"name" => "Boolean"}}
             } = kinds.("JourneyMoves")

      assert %{
               "step" => %{"kind" => "NON_NULL", "ofType" => %{"name" => "Int"}},
               "of" => %{"kind" => "NON_NULL", "ofType" => %{"name" => "Int"}}
             } = kinds.("JourneyProgress")
    end
  end
end
