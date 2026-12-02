defmodule RiddlerGraphQL.SupportsTest.SetsHost do
  @moduledoc false

  # A library's host that exports the optional `present/2`, for these tests
  # only: one Journey, `"J-9101"`, a patron registration under the scope
  # `patron` `P-1001`, at the `patron_name` screen of a version 2 document
  # that writes a titled `group`. `present/2` passes the client's
  # `"supports"` on to `Riddler.Journey.present/3`; every other callback
  # presents with no set named. Every call is sent to the calling process as
  # `{:sets_host_called, callback, args}`.

  @behaviour Riddler.Journey.Host

  alias Riddler.Journey.Scope
  alias Riddler.Screens.Document

  @journey "J-9101"

  @impl true
  def start("patron_registration", %Scope{kind: "patron"} = scope) do
    called(:start, ["patron_registration", scope])
    {:ok, @journey, present_with(%{})}
  end

  def start(_path, _scope), do: {:error, :no_such_journey}

  @impl true
  def present(@journey) do
    called(:present, [@journey])
    {:ok, scope(), present_with(%{})}
  end

  def present(_journey), do: {:error, :no_such_journey}

  @impl true
  def present(@journey, opts) do
    called(:present_2, [@journey, opts])
    {:ok, scope(), present_with(opts)}
  end

  def present(_journey, _opts), do: {:error, :no_such_journey}

  @impl true
  def submit(@journey, submit) do
    called(:submit, [@journey, submit])
    {:ok, present_with(%{})}
  end

  def submit(_journey, _submit), do: {:error, :no_such_journey}

  @impl true
  def back(@journey, back_request) do
    called(:back, [@journey, back_request])
    {:ok, present_with(%{})}
  end

  def back(_journey, _back_request), do: {:error, :no_such_journey}

  @doc false
  def present_draft(@journey, draft) do
    called(:present_draft, [@journey, draft])
    {:ok, present_with(%{})}
  end

  # The screen, presented by riddler with the client's sets where the opts
  # carry them.
  def present_with(opts) do
    document =
      Document.admit(%{
        "schema_version" => 2,
        "id" => "patron_registration",
        "screens" => [
          %{
            "key" => "patron_name",
            "title" => "Your name",
            "elements" => [
              %{
                "type" => "group",
                "key" => "name_card",
                "title" => "Name on your card",
                "elements" => [
                  %{"type" => "text_question", "key" => "given_name", "label" => "Given name"}
                ]
              },
              %{
                "type" => "button",
                "key" => "name_next",
                "label" => "Continue",
                "outcome" => "name_submitted"
              }
            ]
          }
        ]
      })

    status = {:screen, "patron_name", Map.take(opts, ["supports"])}
    {:ok, answer} = Riddler.Journey.present(document, status, %{"context" => %{}})
    answer
  end

  defp called(callback, args), do: send(self(), {:sets_host_called, callback, args})

  defp scope do
    {:ok, scope} = Scope.new("patron", "P-1001")
    scope
  end
end

defmodule RiddlerGraphQL.SupportsTest do
  use ExUnit.Case, async: true

  alias RiddlerGraphQL.Resolvers
  alias RiddlerGraphQL.SupportsTest.SetsHost
  alias RiddlerGraphQL.Test.FixtureHostSchema
  alias RiddlerGraphQL.Test.Host

  @answer """
  __typename
  ... on JourneyScreen {
    screen { key title }
    elements
    moves { outcomes back }
    progress { step of }
  }
  ... on JourneyWaiting { reason retryAfterMs }
  ... on JourneyDone { result }
  """

  @payload "journey answer { #{@answer} } findings { code message field elementKey position { line column } authorMessage }"

  # Each request without `supports`, and the response riddler_graphql 0.1.0
  # gave it, byte for byte: captured by running these documents against the
  # commit tagged v0.1.0 (5bc613b) with riddler 0.9.0, the version it locked,
  # and this suite's test host, and encoded with Jason.
  @golden [
    {~s|query { journey(id: "J-1001") { #{@answer} } }|, "P-1001",
     ~s({"data":{"journey":{"__typename":"JourneyScreen","elements":[{"key":"reminder_email","type":"text_question"}],"moves":{"back":false,"outcomes":["details_submitted"]},"progress":null,"screen":{"key":"patron_details","title":"About you"}}}})},
    {~s|query { journey(id: "J-5001") { #{@answer} } }|, "P-1001",
     ~s({"data":{"journey":{"__typename":"JourneyWaiting","reason":"card_printing","retryAfterMs":5000}}})},
    {~s|mutation { startJourney(path: "patron_registration", scope: {kind: "patron", id: "P-1001"}) { #{@payload} } }|,
     "P-1001",
     ~s({"data":{"startJourney":{"answer":{"__typename":"JourneyScreen","elements":[{"key":"reminder_email","type":"text_question"}],"moves":{"back":false,"outcomes":["details_submitted"]},"progress":null,"screen":{"key":"patron_details","title":"About you"}},"findings":[],"journey":"J-1002"}}})},
    {~s|mutation { submitJourney(journey: "J-2001", screen: "opening_hours", outcome: "hours_set", responses: {opens_at: "09:00"}) { #{@payload} } }|,
     "librarian-7",
     ~s({"data":{"submitJourney":{"answer":{"__typename":"JourneyDone","result":{"branch":"B-12"}},"findings":[],"journey":"J-2001"}}})},
    {~s|mutation { submitJourney(journey: "J-2001", screen: "opening_hours", outcome: "hours_set", responses: {}) { #{@payload} } }|,
     "librarian-7",
     ~s({"data":{"submitJourney":{"answer":null,"findings":[{"authorMessage":null,"code":"response.required","elementKey":"reminder_email","field":null,"message":"a required question has no response","position":null}],"journey":"J-2001"}}})},
    {~s|mutation { goBack(journey: "J-2001", screen: "opening_hours") { #{@payload} } }|,
     "librarian-7",
     ~s({"data":{"goBack":{"answer":{"__typename":"JourneyScreen","elements":[{"key":"opens_at","type":"text_question"},{"key":"open_weekends","type":"boolean_question"}],"moves":{"back":true,"outcomes":["hours_set"]},"progress":null,"screen":{"key":"opening_hours","title":"Opening hours"}},"findings":[],"journey":"J-2001"}}})},
    {~s|query { journey(id: "J-8001") { #{@answer} } }|, "P-1001",
     ~s({"data":{"journey":{"__typename":"JourneyScreen","elements":[{"held":true,"key":"library_pin","label":"Choose a PIN for your library card","required":true,"type":"secret_question"}],"moves":{"back":true,"outcomes":["pin_chosen"]},"progress":null,"screen":{"key":"card_pin","title":"Choose a PIN"}}}})},
    {~s|mutation { goBack(journey: "J-8001", screen: "card_pin") { #{@payload} } }|, "P-1001",
     ~s({"data":{"goBack":{"answer":{"__typename":"JourneyScreen","elements":[{"held":true,"key":"library_pin","label":"Choose a PIN for your library card","required":true,"type":"secret_question"}],"moves":{"back":true,"outcomes":["pin_chosen"]},"progress":null,"screen":{"key":"card_pin","title":"Choose a PIN"}},"findings":[],"journey":"J-8001"}}})}
  ]

  defp run(document, actor, variables \\ %{}) do
    {:ok, result} =
      Absinthe.run(document, FixtureHostSchema,
        variables: variables,
        context: %{riddler_actor: actor}
      )

    result
  end

  defp resolution(actor), do: %{context: %{riddler_actor: actor}}

  defp waiting_crosses(answer) do
    run_answer =
      Absinthe.run(
        "{ presentedAnswer { __typename ... on JourneyWaiting { reason retryAfterMs } } }",
        FixtureHostSchema,
        context: %{answer: answer}
      )

    assert run_answer ==
             {:ok,
              %{
                data: %{
                  "presentedAnswer" => %{
                    "__typename" => "JourneyWaiting",
                    "reason" => "unsupported_elements",
                    "retryAfterMs" => nil
                  }
                }
              }}
  end

  describe "a request without supports" do
    # Sabotage (required): `defp opts(_args), do: %{"supports" =>
    # ["riddler.screens/2"]}` in lib/riddler_graphql/resolvers.ex, so a
    # request that names no set defaults to the newest set. The test host
    # does not export present/2, so each answer is fitted with fit/2 and
    # carries a "hash"; the GraphQL bytes cannot show it, since none of
    # these queries selects `hash`, but the answer the resolver hands on is no
    # longer the host's own and the row goes red on the first assertion
    # after the byte comparison.
    test "answers the 0.1.0 response for a Journey of the previous vocabulary, byte for byte" do
      for {document, actor, response} <- @golden do
        assert Jason.encode!(run(document, actor)) == response
      end

      {:ok, _scope, patron_details} = Host.present("J-1001")
      {:ok, _scope, stored_pin} = Host.present("J-8001")

      assert Resolvers.journey(nil, %{id: "J-1001"}, resolution("P-1001")) ==
               {:ok, patron_details}

      assert Resolvers.journey(nil, %{id: "J-8001"}, resolution("P-1001")) == {:ok, stored_pin}

      assert {:ok, %{answer: ^stored_pin}} =
               Resolvers.go_back(
                 nil,
                 %{journey: "J-8001", screen: "card_pin"},
                 resolution("P-1001")
               )
    end

    # Mutation: `defp opts(%{supports: names}) when is_list(names), do:
    # %{"supports" => names}`, so an empty list is sent on; the row goes red
    # on the opts present/2 is called with.
    test "or with a null or empty one, calls present/2 with no supports and hands on its answer" do
      for args <- [%{}, %{supports: nil}, %{supports: []}] do
        assert {:ok, answer} =
                 Resolvers.journey(
                   nil,
                   Map.put(args, :id, "J-9101"),
                   resolution("P-1001"),
                   nil,
                   SetsHost
                 )

        assert_received {:sets_host_called, :present_2, ["J-9101", opts]}
        assert opts == %{}
        refute_received {:sets_host_called, :present, _args}
        assert answer == SetsHost.present_with(%{})
        refute Map.has_key?(answer, "hash")

        assert [%{"type" => "heading", "key" => "name_card"}, %{"key" => "given_name"} | _rest] =
                 answer["screen"]["elements"]
      end
    end
  end

  describe "a host that exports present/2" do
    # Mutation: `defp present_2?(_host), do: false`; present/1 is called and
    # the answer is the flattened one, and the row goes red on the present/2
    # call.
    test "is handed the sets on the read, and its answer is handed on as it answered it" do
      supports = ["riddler.screens/2"]

      assert {:ok, answer} =
               Resolvers.journey(
                 nil,
                 %{id: "J-9101", supports: supports},
                 resolution("P-1001"),
                 nil,
                 SetsHost
               )

      assert_received {:sets_host_called, :present_2, ["J-9101", %{"supports" => ^supports}]}
      refute_received {:sets_host_called, :present, _args}
      assert answer == SetsHost.present_with(%{"supports" => supports})
      assert [%{"type" => "group", "key" => "name_card"} | _rest] = answer["screen"]["elements"]
    end

    # Mutation: in journey/5, `read/3` replaced by `call(host, :present,
    # [journey])`; the row goes red on the present/2 call.
    test "is handed the sets for the screen a draft starts from" do
      supports = ["riddler.screens/2"]

      assert {:ok, answer} =
               Resolvers.journey(
                 nil,
                 %{id: "J-9101", supports: supports, draft: %{"given_name" => "Ada"}},
                 resolution("P-1001"),
                 {SetsHost, :present_draft},
                 SetsHost
               )

      assert_received {:sets_host_called, :present_2, ["J-9101", %{"supports" => ^supports}]}
      assert_received {:sets_host_called, :present_draft, ["J-9101", %{"given_name" => "Ada"}]}
      assert answer == SetsHost.present_with(%{})
    end

    # Mutation: `after_step/4` answers `{:ok, answer}`, the callback's own,
    # for a host that exports present/2; the row goes red on the present/2
    # call after the step.
    test "is read again with the sets after a start, a submit and a back" do
      supports = ["riddler.screens/2"]
      tree = SetsHost.present_with(%{"supports" => supports})
      res = resolution("P-1001")

      assert {:ok, %{journey: "J-9101", answer: ^tree, findings: []}} =
               Resolvers.start_journey(
                 nil,
                 %{
                   path: "patron_registration",
                   scope: %{kind: "patron", id: "P-1001"},
                   supports: supports
                 },
                 res,
                 SetsHost
               )

      assert_received {:sets_host_called, :start, _args}
      assert_received {:sets_host_called, :present_2, ["J-9101", %{"supports" => ^supports}]}

      assert {:ok, %{answer: ^tree, findings: []}} =
               Resolvers.submit_journey(
                 nil,
                 %{
                   journey: "J-9101",
                   screen: "patron_name",
                   outcome: "name_submitted",
                   responses: %{"given_name" => "Ada"},
                   supports: supports
                 },
                 res,
                 SetsHost
               )

      assert_received {:sets_host_called, :submit, _args}
      assert_received {:sets_host_called, :present_2, ["J-9101", %{"supports" => ^supports}]}

      assert {:ok, %{answer: ^tree, findings: []}} =
               Resolvers.go_back(
                 nil,
                 %{journey: "J-9101", screen: "patron_name", supports: supports},
                 res,
                 SetsHost
               )

      assert_received {:sets_host_called, :back, _args}
      assert_received {:sets_host_called, :present_2, ["J-9101", %{"supports" => ^supports}]}
    end

    # Mutation: in journey/5, `read/3` replaced by `call(host, :present,
    # [journey])`; the present/1 answer is handed on unfitted, a screen, and
    # the row goes red on the refusal.
    test "routes the refusal, which crosses as the JourneyWaiting it is" do
      assert {:ok, answer} =
               Resolvers.journey(
                 nil,
                 %{id: "J-9101", supports: ["library.kinds/1"]},
                 resolution("P-1001"),
                 nil,
                 SetsHost
               )

      assert answer == %{"state" => "waiting", "reason" => "unsupported_elements"}
      waiting_crosses(answer)
    end
  end

  describe "a host that does not export present/2" do
    @read """
    query ($id: ID!, $supports: [String!]) {
      journey(id: $id, supports: $supports) {
        __typename
        ... on JourneyScreen { screen { key } }
        ... on JourneyWaiting { reason retryAfterMs }
      }
    }
    """

    @refused %{
      "__typename" => "JourneyWaiting",
      "reason" => "unsupported_elements",
      "retryAfterMs" => nil
    }

    # Mutation: `fit/3` answers `answer` whatever the sets; the screen with
    # the unknown `pin_panel` crosses as a screen and the row goes red.
    test "has the read fitted to the sets named, and the refusal crosses as a JourneyWaiting" do
      assert run(@read, "P-1001", %{"id" => "J-4001", "supports" => ["riddler.screens/2"]}) ==
               %{data: %{"journey" => @refused}}

      assert run(@read, "P-1001", %{"id" => "J-1001", "supports" => ["library.kinds/1"]}) ==
               %{data: %{"journey" => @refused}}

      assert run(@read, "P-1001", %{"id" => "J-1001", "supports" => ["riddler.screens/2"]}) ==
               %{
                 data: %{
                   "journey" => %{
                     "__typename" => "JourneyScreen",
                     "screen" => %{"key" => "patron_details"}
                   }
                 }
               }

      assert_received {:host_called, :present, ["J-1001"]}
    end

    # Mutation: `after_step/4` answers `{:ok, answer}` unfitted; goBack's
    # screen crosses as a screen and the row goes red.
    test "has each mutation's answer fitted to the sets named" do
      start = """
      mutation ($supports: [String!]) {
        startJourney(path: "patron_registration", scope: {kind: "patron", id: "P-1001"}, supports: $supports) {
          answer { __typename ... on JourneyWaiting { reason retryAfterMs } }
        }
      }
      """

      back = """
      mutation ($supports: [String!]) {
        goBack(journey: "J-2001", screen: "opening_hours", supports: $supports) {
          answer { __typename ... on JourneyWaiting { reason retryAfterMs } }
        }
      }
      """

      submit = """
      mutation ($supports: [String!]) {
        submitJourney(journey: "J-2001", screen: "opening_hours", outcome: "hours_set",
                      responses: {opens_at: "09:00"}, supports: $supports) {
          answer { __typename }
        }
      }
      """

      kinds = %{"supports" => ["library.kinds/1"]}

      assert run(start, "P-1001", kinds) ==
               %{data: %{"startJourney" => %{"answer" => @refused}}}

      assert run(back, "librarian-7", kinds) == %{data: %{"goBack" => %{"answer" => @refused}}}

      assert run(back, "librarian-7", %{"supports" => ["riddler.screens/1"]}) ==
               %{data: %{"goBack" => %{"answer" => %{"__typename" => "JourneyScreen"}}}}

      assert run(submit, "librarian-7", kinds) ==
               %{data: %{"submitJourney" => %{"answer" => %{"__typename" => "JourneyDone"}}}}
    end

    # Mutation: in present_draft/6, `{:ok, answer} -> {:ok, answer}` in
    # place of the fit; the draft function's answer is handed on as the
    # function answered it and the row goes red.
    test "has the draft function's answer fitted to the sets named" do
      opts = %{"supports" => ["riddler.screens/2"]}
      draft = %{"open_weekends" => true}
      {:ok, drafted} = Host.present_draft("J-2001", draft)
      {:ok, fitted} = Riddler.Journey.fit(drafted, opts)
      assert fitted != drafted

      assert Resolvers.journey(
               nil,
               %{id: "J-2001", draft: draft, supports: opts["supports"]},
               resolution("librarian-7")
             ) == {:ok, fitted}

      assert_received {:host_called, :present_draft, ["J-2001", ^draft]}
    end
  end
end
