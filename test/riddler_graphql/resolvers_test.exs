defmodule RiddlerGraphQL.ResolversTest do
  use ExUnit.Case, async: true

  alias Riddler.Journey.Scope
  alias RiddlerGraphQL.Test.Access
  alias RiddlerGraphQL.Test.FixtureHostSchema

  @journey """
  query ($id: ID!) {
    journey(id: $id) { ... on JourneyScreen { screen { key } moves { outcomes back } } }
  }
  """

  @start """
  mutation ($path: ID!, $kind: String!, $id: String!) {
    startJourney(path: $path, scope: {kind: $kind, id: $id}) {
      journey
      answer { ... on JourneyScreen { screen { key } } }
      findings { code }
    }
  }
  """

  @submit """
  mutation ($journey: ID!, $screen: String!, $outcome: String!, $responses: RiddlerJSON!) {
    submitJourney(journey: $journey, screen: $screen, outcome: $outcome, responses: $responses) {
      journey
      answer {
        ... on JourneyWaiting { reason retryAfterMs }
        ... on JourneyDone { result }
      }
      findings { code field elementKey }
    }
  }
  """

  @back """
  mutation ($journey: ID!, $screen: String!) {
    goBack(journey: $journey, screen: $screen) {
      journey
      answer { ... on JourneyScreen { screen { key } } }
      findings { code }
    }
  }
  """

  defp run(document, variables, actor) do
    Absinthe.run(document, FixtureHostSchema,
      variables: variables,
      context: %{riddler_actor: actor}
    )
  end

  defp patron_scope, do: %Scope{kind: "patron", id: "P-1001"}
  defp branch_scope, do: %Scope{kind: "branch", id: "B-12"}

  describe "journey" do
    # Mutation: `:present` -> `:submit` in journey/3's check; the row goes red
    # on the operation the access module was asked.
    test "answers where the Journey is after present/1 and the check with :present" do
      assert run(@journey, %{"id" => "J-1001"}, "P-1001") ==
               {:ok,
                %{
                  data: %{
                    "journey" => %{
                      "screen" => %{"key" => "patron_details"},
                      "moves" => %{"outcomes" => ["details_submitted"], "back" => false}
                    }
                  }
                }}

      assert_received {:host_called, :present, ["J-1001"]}
      assert_received {:access_asked, "P-1001", %Scope{kind: "patron", id: "P-1001"}, :present}
    end

    # Mutation: return `{:ok, answer}` in journey/3 when the check refuses;
    # the row goes red on the forbidden Journey's screen.
    test "answers an unknown Journey and a forbidden one with the same error, byte for byte" do
      unknown = run(@journey, %{"id" => "J-9999"}, "P-1001")
      forbidden = run(@journey, %{"id" => "J-1001"}, "P-2002")

      assert {:ok, %{errors: [_error]}} = unknown
      assert unknown == forbidden
      assert {:ok, %{data: %{"journey" => nil}, errors: [error]}} = forbidden

      assert Map.take(error, [:message, :extensions]) ==
               %{message: "no such journey", extensions: %{code: "NO_SUCH_JOURNEY"}}
    end

    # Mutation: read the actor with `Map.get(context, :current_user)` in
    # check/3; the row goes red refusing the actor under the configured key.
    test "reads the actor from the context under the configured key, and nowhere else" do
      assert {:ok, %{data: %{"journey" => %{}}}} =
               Absinthe.run(@journey, FixtureHostSchema,
                 variables: %{"id" => "J-1001"},
                 context: %{riddler_actor: "P-1001"}
               )

      refused =
        Absinthe.run(@journey, FixtureHostSchema,
          variables: %{"id" => "J-1001"},
          context: %{current_user: "P-1001"}
        )

      assert refused == run(@journey, %{"id" => "J-9999"}, "P-1001")
      assert_received {:host_called, :present, ["J-1001"]}
    end
  end

  describe "startJourney" do
    # Mutation: read the actor with `Map.get(context, :current_user)` in
    # check/3; the row goes red on the start refused.
    test "asks the check with :present and the scope built, then starts" do
      assert run(@start, start_vars("patron", "P-1001"), "P-1001") ==
               {:ok,
                %{
                  data: %{
                    "startJourney" => %{
                      "journey" => "J-1002",
                      "answer" => %{"screen" => %{"key" => "patron_details"}},
                      "findings" => []
                    }
                  }
                }}

      assert_received {:access_asked, "P-1001", %Scope{kind: "patron", id: "P-1001"}, :present}
      assert_received {:host_called, :start, ["patron_registration", scope]}
      assert scope == patron_scope()
    end

    # Mutation: move `{:ok, journey, answer} <- @host.start(path, scope)`
    # above the check in start_journey/3; the row goes red on the start
    # called for a scope the actor does not belong to.
    test "a scope the actor does not belong to is refused and nothing is started" do
      forbidden = run(@start, start_vars("patron", "P-1001"), "P-2002")
      refute_received {:host_called, :start, _args}

      assert {:ok, %{data: %{"startJourney" => nil}, errors: [_error]}} = forbidden
      assert forbidden == run_unknown_start()
    end

    # Mutation: read the actor with `Map.get(context, :current_user)` in
    # check/3; the row goes red on the forbidden scope's answer differing
    # from the Path's.
    test "a Path the host does not have answers the same error as a forbidden scope" do
      forbidden = run(@start, start_vars("patron", "P-1001"), "P-2002")

      no_path =
        run(@start, %{start_vars("patron", "P-1001") | "path" => "branch_hours"}, "P-1001")

      assert no_path == forbidden
      assert_received {:host_called, :start, ["branch_hours", _scope]}
    end

    # Mutation: skip to_scope/1 and build `%Scope{kind: kind, id: id}`
    # in start_journey/3; the row goes red on the empty id reaching the check.
    test "an invalid scope answers its own error and asks nothing of the host" do
      assert {:ok,
              %{
                data: %{"startJourney" => nil},
                errors: [%{message: "invalid journey scope", extensions: extensions}]
              }} = run(@start, start_vars("patron", ""), "P-1001")

      assert extensions == %{code: "INVALID_JOURNEY_SCOPE"}
      refute_received {:access_asked, _actor, _scope, _operation}
      refute_received {:host_called, _callback, _args}
    end
  end

  describe "submitJourney" do
    # Mutation: pass `"outcome" => args.screen` in submit_journey/3; the row
    # goes red on the submit the host was handed.
    test "asks the check with :submit, then hands the decoded submit to submit/2" do
      variables = submit_vars("J-1001", %{"reminder_email" => "ada@example.com"})

      assert run(@submit, variables, "P-1001") ==
               {:ok,
                %{
                  data: %{
                    "submitJourney" => %{
                      "journey" => "J-1001",
                      "answer" => %{"reason" => "card_printing", "retryAfterMs" => 5000},
                      "findings" => []
                    }
                  }
                }}

      assert_received {:access_asked, "P-1001", scope, :submit}
      assert scope == patron_scope()

      assert_received {:host_called, :submit,
                       [
                         "J-1001",
                         %{
                           "screen" => "patron_details",
                           "outcome" => "details_submitted",
                           "responses" => %{"reminder_email" => "ada@example.com"}
                         }
                       ]}
    end

    # Mutation: call `apply(@host, operation, [journey, request])` without
    # decode_submit/1 in step/4; the row goes red on submit/2 being called.
    test "a submit the decoder refuses answers its findings and calls no submit/2" do
      variables = submit_vars("J-1001", "ada@example.com")

      assert run(@submit, variables, "P-1001") ==
               {:ok,
                %{
                  data: %{
                    "submitJourney" => %{
                      "journey" => "J-1001",
                      "answer" => nil,
                      "findings" => [
                        %{
                          "code" => "submit.invalid_field",
                          "field" => "responses",
                          "elementKey" => nil
                        }
                      ]
                    }
                  }
                }}

      refute_received {:host_called, :submit, _args}
    end

    # Mutation: decode_submit/1 before the check in step/4; the row goes red
    # on a finding answered to an actor the check refuses.
    test "an actor the check refuses is answered the refusal, never a finding" do
      assert run(@submit, submit_vars("J-1001", "ada@example.com"), "P-2002") ==
               refusal_for(@submit, submit_vars("J-9999", "ada@example.com"))

      assert {:ok, %{errors: [_error]}} =
               run(@submit, submit_vars("J-1001", "ada@example.com"), "P-2002")

      refute_received {:host_called, :submit, _args}
    end

    # Mutation: answer `{:error, @refusal}` for every `{:error, findings}` in
    # step/4; the row goes red on the host's finding.
    test "findings the host answers come back in the payload" do
      assert run(@submit, submit_vars("J-1001", %{}), "P-1001") ==
               {:ok,
                %{
                  data: %{
                    "submitJourney" => %{
                      "journey" => "J-1001",
                      "answer" => nil,
                      "findings" => [
                        %{
                          "code" => "response.required",
                          "field" => nil,
                          "elementKey" => "reminder_email"
                        }
                      ]
                    }
                  }
                }}
    end

    # Mutation: drop `:ok <- check(resolution, scope, operation)` from
    # step/4; the row goes red on the forbidden submit being taken.
    test "submit/2 answering no such journey is the same error as a forbidden Journey" do
      gone = run(@submit, submit_vars("J-3001", %{"opens_at" => "09:00"}), "librarian-7")
      forbidden = run(@submit, submit_vars("J-2001", %{"opens_at" => "09:00"}), "P-2002")

      assert_received {:host_called, :submit, ["J-3001", _submit]}
      assert gone == forbidden
      assert {:ok, %{errors: [_error]}} = gone
    end

    # Mutation (required): ask the check on the read only, dropping
    # `:ok <- check(resolution, scope, operation)` from step/4; the row goes
    # red on the revoked librarian's submit reaching submit/2.
    test "a membership revoked between a read and a submit is refused at the submit" do
      assert {:ok, %{data: %{"journey" => %{"screen" => %{"key" => "opening_hours"}}}}} =
               run(@journey, %{"id" => "J-2001"}, "librarian-7")

      Access.revoke("librarian-7", "B-12")

      assert run(@submit, submit_vars("J-2001", %{"opens_at" => "09:00"}), "librarian-7") ==
               refusal_for(@submit, submit_vars("J-9999", %{"opens_at" => "09:00"}))

      refute_received {:host_called, :submit, _args}
    end

    # Mutation: `:present` for every operation in step/4's check; the row
    # goes red on the read-only volunteer's submit being taken.
    test "a member the access module allows to read but not to submit is refused" do
      assert {:ok, %{data: %{"journey" => %{}}}} =
               run(@journey, %{"id" => "J-2001"}, "volunteer-3")

      assert run(@submit, submit_vars("J-2001", %{"opens_at" => "09:00"}), "volunteer-3") ==
               refusal_for(@submit, submit_vars("J-9999", %{"opens_at" => "09:00"}))

      assert_received {:access_asked, "volunteer-3", _scope, :submit}
      refute_received {:host_called, :submit, _args}
    end
  end

  describe "goBack" do
    # Mutation: pass `%{"screen" => screen}` without `"back" => true` in
    # go_back/3; the decoder then answers findings and the row goes red.
    test "asks the check with :back, then hands the decoded back request to back/2" do
      assert run(@back, %{"journey" => "J-2001", "screen" => "opening_hours"}, "librarian-7") ==
               {:ok,
                %{
                  data: %{
                    "goBack" => %{
                      "journey" => "J-2001",
                      "answer" => %{"screen" => %{"key" => "opening_hours"}},
                      "findings" => []
                    }
                  }
                }}

      assert_received {:access_asked, "librarian-7", scope, :back}
      assert scope == branch_scope()

      assert_received {:host_called, :back,
                       ["J-2001", %{"screen" => "opening_hours", "back" => true}]}
    end

    # Mutation: drop `:ok <- check(resolution, scope, operation)` from
    # step/4; the row goes red on back/2 being called for the volunteer.
    test "a back the check refuses answers the refusal and calls no back/2" do
      forbidden = run(@back, %{"journey" => "J-2001", "screen" => "opening_hours"}, "volunteer-3")
      unknown = run(@back, %{"journey" => "J-9999", "screen" => "opening_hours"}, "volunteer-3")
      gone = run(@back, %{"journey" => "J-3001", "screen" => "opening_hours"}, "librarian-7")

      assert forbidden == unknown
      assert gone == unknown
      assert {:ok, %{data: %{"goBack" => nil}, errors: [_error]}} = unknown
      assert_received {:host_called, :back, ["J-3001", _request]}
      refute_received {:host_called, :back, ["J-2001", _request]}
    end
  end

  # Mutation: answer `%{message: "journey gone", ...}` for a refusal in
  # step/4 only; the row goes red on the submit's and the back's error
  # differing from the query's.
  # Mutation: answer `%{message: "no such path", ...}` for a refusal in
  # start_journey/3; the row goes red on the start's error.
  test "every root field's refusal is the one error: no such journey, NO_SUCH_JOURNEY" do
    refusals = [
      run(@journey, %{"id" => "J-9999"}, "P-1001"),
      run(@start, %{start_vars("patron", "P-1001") | "path" => "branch_hours"}, "P-1001"),
      run(@submit, submit_vars("J-3001", %{"opens_at" => "09:00"}), "librarian-7"),
      run(@back, %{"journey" => "J-3001", "screen" => "opening_hours"}, "librarian-7")
    ]

    for {:ok, %{data: data, errors: [error]}} <- refusals do
      assert [nil] == Map.values(data)

      assert Map.take(error, [:message, :extensions]) ==
               %{message: "no such journey", extensions: %{code: "NO_SUCH_JOURNEY"}}
    end

    assert length(for {:ok, %{errors: [_error]}} <- refusals, do: :refused) == 4
  end

  # The refusal another Journey id answers for the same document: same
  # document, so the same path and location, byte for byte.
  defp refusal_for(document, variables), do: run(document, variables, "P-1001")

  defp run_unknown_start,
    do: run(@start, %{start_vars("patron", "P-1001") | "path" => "branch_hours"}, "P-1001")

  defp start_vars(kind, id),
    do: %{"path" => "patron_registration", "kind" => kind, "id" => id}

  defp submit_vars(journey, responses) do
    screen = if journey == "J-1001", do: "patron_details", else: "opening_hours"
    outcome = if journey == "J-1001", do: "details_submitted", else: "hours_set"

    %{"journey" => journey, "screen" => screen, "outcome" => outcome, "responses" => responses}
  end
end
