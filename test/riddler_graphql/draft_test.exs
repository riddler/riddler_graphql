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

  defp elements(keys), do: Enum.map(keys, &%{"type" => "text_question", "key" => &1})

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
                    "elements" => elements(["opens_at", "weekend_hours"])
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

  # Mutation: pass `draft` to the draft function without `Map.drop/2` in
  # present_draft/4; the row goes red on what the function received.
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

  # Mutation: drop present_draft/4's last clause and call the function
  # whatever the state; the row goes red on the function called.
  test "a Journey that is not on a screen is answered as the read, with no function call" do
    with_draft = run(%{"id" => "J-5001", "draft" => %{"card_name" => "Ada"}}, "P-1001")

    assert with_draft == {:ok, %{data: %{"journey" => %{"reason" => "card_printing"}}}}
    assert with_draft == run(%{"id" => "J-5001"}, "P-1001")
    refute_received {:host_called, :present_draft, _args}
  end

  # Mutation: answer `{:ok, %{}}` for `{:error, :no_such_journey}` from the
  # draft function in present_draft/4; the row goes red on the answer.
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
