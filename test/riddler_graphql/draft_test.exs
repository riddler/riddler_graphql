defmodule RiddlerGraphQL.DraftTest.NoDraftSchema do
  @moduledoc false

  # A host schema whose build names no draft function: its `journey` field
  # resolves through the same resolver with the draft function left out, as
  # a build with no `:draft` configured reads it.

  use Absinthe.Schema

  alias RiddlerGraphQL.Resolvers

  import_types(RiddlerGraphQL.Types.JSON)
  import_types(RiddlerGraphQL.Types.Answer)
  import_types(RiddlerGraphQL.Types.Finding)

  query do
    field :journey, :journey_answer do
      arg(:id, non_null(:id))
      arg(:draft, :riddler_json)
      resolve(fn parent, args, resolution -> Resolvers.journey(parent, args, resolution, nil) end)
    end
  end
end

defmodule RiddlerGraphQL.DraftTest do
  use ExUnit.Case, async: true

  alias Riddler.Journey.Scope
  alias RiddlerGraphQL.DraftTest.NoDraftSchema
  alias RiddlerGraphQL.Test.FixtureHostSchema

  @journey """
  query ($id: ID!, $draft: RiddlerJSON) {
    journey(id: $id, draft: $draft) {
      ... on JourneyScreen { screen { key } elements }
      ... on JourneyWaiting { reason }
    }
  }
  """

  defp run(variables, actor, schema \\ FixtureHostSchema) do
    Absinthe.run(@journey, schema, variables: variables, context: %{riddler_actor: actor})
  end

  # Every message the test host and access module sent, in the order sent.
  defp calls(acc \\ []) do
    receive do
      {:host_called, _callback, _args} = call -> calls([call | acc])
      {:access_asked, _actor, _scope, _operation} = asked -> calls([asked | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  # Every draft the draft function received, in the order received.
  defp drafts(journey) do
    for {:host_called, :present_draft, [^journey, draft]} <- calls(), do: draft
  end

  @refusal %{message: "no such journey", extensions: %{code: "NO_SUCH_JOURNEY"}}

  # Mutation: call the draft function before `check/4` in journey/4 (a
  # `present_draft` step above `:ok <- check(...)`); the row goes red on the
  # order of the calls.
  test "a draft is checked with :present after present/1, then the draft function answers" do
    variables = %{"id" => "J-2001", "draft" => %{"open_weekends" => true}}

    assert run(variables, "librarian-7") ==
             {:ok,
              %{
                data: %{
                  "journey" => %{
                    "screen" => %{"key" => "opening_hours"},
                    "elements" => [
                      %{"type" => "text_question", "key" => "opens_at"},
                      %{"type" => "boolean_question", "key" => "open_weekends"},
                      %{"type" => "text_question", "key" => "weekend_hours"}
                    ]
                  }
                }
              }}

    assert calls() == [
             {:host_called, :present, ["J-2001"]},
             {:access_asked, "librarian-7", %Scope{kind: "branch", id: "B-12"}, :present},
             {:host_called, :present_draft, ["J-2001", %{"open_weekends" => true}]}
           ]
  end

  # Mutation: call the draft function before `check/4` in journey/4; the
  # row goes red on the draft function called for a forbidden actor.
  test "a refused check calls no draft function and answers nothing of present/1" do
    forbidden = run(%{"id" => "J-2001", "draft" => %{"open_weekends" => true}}, "P-2002")
    refute_received {:host_called, :present_draft, _args}

    assert {:ok, %{data: %{"journey" => nil}, errors: [error]}} = forbidden
    assert Map.take(error, [:message, :extensions]) == @refusal
    assert forbidden == run(%{"id" => "J-9999", "draft" => %{"open_weekends" => true}}, "P-2002")
  end

  # Mutation: start fixpoint/5 with no secret keys (`[]` for
  # `secret_keys(elements)` in present_draft/4); the row goes red on what
  # the function received.
  test "a secret question's response is dropped from the draft before the function sees it" do
    draft = %{"card_name" => "Ada Lovelace", "library_pin" => "4711", "pin_confirm" => "4711"}

    assert {:ok, %{data: %{"journey" => %{"screen" => %{"key" => "library_card"}}}}} =
             run(%{"id" => "J-4001", "draft" => draft}, "P-1001")

    assert_received {:host_called, :present_draft, ["J-4001", received]}
    assert received == %{"card_name" => "Ada Lovelace"}
  end

  # Mutation: answer `[]` from secret_key/1's `"elements"` clause; the row
  # goes red on the nested secret question's response reaching the function.
  test "a secret question inside another element is dropped too" do
    draft = %{"pin_confirm" => "4711"}

    assert {:ok, %{data: %{"journey" => %{}}}} =
             run(%{"id" => "J-4001", "draft" => draft}, "P-1001")

    assert_received {:host_called, :present_draft, ["J-4001", received]}
    assert received == %{}
  end

  # Mutation: keep a secret question's key in kept/3 (drop its
  # `MapSet.difference/2`); the row goes red on `card_pin` reaching the
  # function.
  test "a secret question in a candidate the stored screen does not show is dropped too" do
    draft = %{
      "card_kind" => "digital",
      "card_pin" => "4711",
      "mailing_address" => "1 Reading Room Lane"
    }

    assert {:ok, %{data: %{"journey" => %{"screen" => %{"key" => "card_delivery"}} = screen}}} =
             run(%{"id" => "J-6001", "draft" => draft}, "P-1001")

    assert %{"type" => "secret_question", "key" => "card_pin", "held" => false} in screen[
             "elements"
           ]

    assert drafts("J-6001") == [
             %{"card_kind" => "digital", "mailing_address" => "1 Reading Room Lane"}
           ]
  end

  # Mutation: send the whole draft in fixpoint/5 (`Map.take/2` left out);
  # the row goes red on `staff_note` reaching the function.
  test "a key no screen has shown never reaches the function; each new shown key is sent" do
    draft = %{"open_weekends" => true, "weekend_hours" => "10:00-14:00", "staff_note" => "keys"}

    assert {:ok, %{data: %{"journey" => %{"screen" => %{"key" => "opening_hours"}}}}} =
             run(%{"id" => "J-2001", "draft" => draft}, "librarian-7")

    assert drafts("J-2001") == [
             %{"open_weekends" => true},
             %{"open_weekends" => true, "weekend_hours" => "10:00-14:00"}
           ]
  end

  # Mutation: answer `{:ok, answer}` in fixpoint/5 whatever the kept keys;
  # the row goes red on the one call.
  test "the function is called again while an answer shows a key the draft carries, then stops" do
    draft = %{
      "open_monday" => true,
      "open_tuesday" => true,
      "open_wednesday" => false,
      "staff_note" => "keys"
    }

    assert {:ok, %{data: %{"journey" => %{"elements" => elements}}}} =
             run(%{"id" => "J-7001", "draft" => draft}, "librarian-7")

    assert Enum.map(elements, & &1["key"]) ==
             ~w(open_monday open_tuesday open_wednesday open_thursday)

    assert drafts("J-7001") == [
             %{"open_monday" => true},
             %{"open_monday" => true, "open_tuesday" => true},
             %{"open_monday" => true, "open_tuesday" => true, "open_wednesday" => false}
           ]
  end

  # Mutation: answer the refusal for an answer that is not a screen in
  # fixpoint/5; the row goes red on the answer.
  test "a function answering a state that is not a screen is answered as it is" do
    assert run(%{"id" => "J-6001", "draft" => %{"card_kind" => "later"}}, "P-1001") ==
             {:ok, %{data: %{"journey" => %{"reason" => "card_printing"}}}}

    assert drafts("J-6001") == [%{"card_kind" => "later"}]
  end

  # Mutation: drop present_draft/4's last clause and call the function
  # whatever the state; the row goes red on the function called.
  test "a Journey that is not on a screen is answered as the read, with no function call" do
    with_draft = run(%{"id" => "J-5001", "draft" => %{"card_name" => "Ada"}}, "P-1001")

    assert with_draft == {:ok, %{data: %{"journey" => %{"reason" => "card_printing"}}}}
    assert with_draft == run(%{"id" => "J-5001"}, "P-1001")
    refute_received {:host_called, :present_draft, _args}
  end

  # Mutation: answer `{:ok, %{}}` for `{:error, :no_such_journey}` from the
  # draft function in fixpoint/5; the row goes red on the answer.
  test "a draft function answering no such journey is the one refusal" do
    gone = run(%{"id" => "J-3001", "draft" => %{"opens_at" => "09:00"}}, "librarian-7")

    assert_received {:host_called, :present_draft, ["J-3001", _draft]}
    assert gone == run(%{"id" => "J-9999", "draft" => %{"opens_at" => "09:00"}}, "librarian-7")
    assert {:ok, %{errors: [error]}} = gone
    assert Map.take(error, [:message, :extensions]) == @refusal
  end

  # Mutation: answer `{:error, @draft_not_supported}` from present_draft/4's
  # `not is_map(draft)` clause; the row goes red on the message.
  test "a draft that is not an object is refused and the function is not called" do
    for draft <- ["open_weekends", 7, true] do
      assert {:ok, %{data: %{"journey" => nil}, errors: [error]}} =
               run(%{"id" => "J-2001", "draft" => draft}, "librarian-7")

      assert Map.take(error, [:message, :extensions]) == %{message: "draft is not an object"}
    end

    refute_received {:host_called, :present_draft, _args}
  end

  # Mutation: treat a null draft as `%{}` in journey/4; the row goes red on
  # the function called.
  test "a null draft is the read without one" do
    assert run(%{"id" => "J-2001", "draft" => nil}, "librarian-7") ==
             run(%{"id" => "J-2001"}, "librarian-7")

    refute_received {:host_called, :present_draft, _args}
  end

  describe "with no draft function configured" do
    # Mutation: answer `{:ok, answer}` from present_draft/4's `nil` clause;
    # the row goes red on the screen answered.
    test "a draft is refused DRAFT_NOT_SUPPORTED after the check passes" do
      assert {:ok, %{data: %{"journey" => nil}, errors: [error]}} =
               run(%{"id" => "J-2001", "draft" => %{}}, "librarian-7", NoDraftSchema)

      assert Map.take(error, [:message, :extensions]) ==
               %{message: "draft not supported", extensions: %{code: "DRAFT_NOT_SUPPORTED"}}

      assert_received {:access_asked, "librarian-7", _scope, :present}
    end

    # Mutation: refuse a draft with no function before `check/4` in
    # journey/4; the row goes red on the forbidden actor told drafts are not
    # supported.
    test "an actor the check refuses is answered the one refusal, not DRAFT_NOT_SUPPORTED" do
      assert {:ok, %{errors: [error]}} =
               run(%{"id" => "J-2001", "draft" => %{}}, "P-2002", NoDraftSchema)

      assert Map.take(error, [:message, :extensions]) == @refusal
    end

    # Mutation: answer `{:error, @draft_not_supported}` whenever the function
    # is nil in journey/4; the row goes red on the read without a draft.
    test "the read without a draft is unchanged" do
      assert run(%{"id" => "J-2001"}, "librarian-7", NoDraftSchema) ==
               run(%{"id" => "J-2001"}, "librarian-7")
    end
  end
end
