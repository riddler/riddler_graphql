defmodule RiddlerGraphQL.SecretTest do
  # Not async: the log is captured at :debug across the whole run, and a
  # line another test logs meanwhile would be captured with it.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  require Logger

  alias Riddler.Screens.Document
  alias RiddlerGraphQL.Test.FixtureHostSchema
  alias RiddlerGraphQL.Test.Host

  # The PIN a new patron chooses for a library card, typed into a secret
  # question. It crosses only as a mutation variable.
  @secret "8c41-library-pin-never-echoed"

  @start """
  mutation ($path: ID!, $kind: String!, $id: String!) {
    startJourney(path: $path, scope: {kind: $kind, id: $id}) {
      journey
      answer { ... on JourneyScreen { screen { key title } elements moves { outcomes back } } }
      findings { code message field elementKey authorMessage }
    }
  }
  """

  @submit """
  mutation ($journey: ID!, $screen: String!, $outcome: String!, $responses: RiddlerJSON!) {
    submitJourney(journey: $journey, screen: $screen, outcome: $outcome, responses: $responses) {
      journey
      answer {
        ... on JourneyScreen { screen { key title } elements moves { outcomes back } }
        ... on JourneyWaiting { reason retryAfterMs }
        ... on JourneyDone { result }
      }
      findings { code message field elementKey authorMessage }
    }
  }
  """

  @back """
  mutation ($journey: ID!, $screen: String!) {
    goBack(journey: $journey, screen: $screen) {
      journey
      answer { ... on JourneyScreen { screen { key title } elements moves { outcomes back } } }
      findings { code message field elementKey authorMessage }
    }
  }
  """

  @presented """
  query {
    presentedAnswer { ... on JourneyScreen { screen { key } elements } }
  }
  """

  defp run(document, variables, actor) do
    Absinthe.run(document, FixtureHostSchema,
      variables: variables,
      context: %{riddler_actor: actor}
    )
  end

  defp submit_vars(journey, screen, outcome, responses) do
    %{"journey" => journey, "screen" => screen, "outcome" => outcome, "responses" => responses}
  end

  # A result as a client reads it: the JSON body, and every term of it.
  defp carries_secret?(result) do
    {:ok, body} = result
    json = JSON.encode!(body)
    term = inspect(body, limit: :infinity, printable_limit: :infinity)
    String.contains?(json, @secret) or String.contains?(term, @secret)
  end

  # Mutation: put `inspect(request)` into the message of each finding in
  # step/4's findings payload (the responses echoed in the payload); the row
  # goes red on the refused submit's body carrying the secret. Mutation: a
  # `Logger.debug(inspect(args))` at the top of submit_journey/3; the row
  # goes red on the captured log. Mutation: `message: "no such journey: " <>
  # inspect(request)` in step/4's refusal; the row goes red on the refused
  # check's error.
  test "a secret crosses a start, a submit, the refused submits and a back, and comes back in nothing" do
    {results, log} =
      with_log([level: :debug], fn ->
        Logger.debug("the log is captured at debug")

        %{
          start:
            run(
              @start,
              %{"path" => "patron_registration", "kind" => "patron", "id" => "P-1001"},
              "P-1001"
            ),
          taken:
            run(
              @submit,
              submit_vars("J-1001", "patron_details", "details_submitted", %{
                "reminder_email" => "ada@example.com",
                "library_pin" => @secret
              }),
              "P-1001"
            ),
          findings:
            run(
              @submit,
              submit_vars("J-1001", "patron_details", "details_submitted", %{
                "library_pin" => @secret
              }),
              "P-1001"
            ),
          refused_check:
            run(
              @submit,
              submit_vars("J-2001", "opening_hours", "hours_set", %{"library_pin" => @secret}),
              "volunteer-3"
            ),
          gone:
            run(
              @submit,
              submit_vars("J-3001", "opening_hours", "hours_set", %{"library_pin" => @secret}),
              "librarian-7"
            ),
          not_an_object:
            run(
              @submit,
              submit_vars("J-1001", "patron_details", "details_submitted", @secret),
              "P-1001"
            ),
          a_list:
            run(
              @submit,
              submit_vars("J-1001", "patron_details", "details_submitted", [@secret]),
              "P-1001"
            ),
          back:
            run(
              @back,
              %{"journey" => "J-2001", "screen" => "opening_hours"},
              "librarian-7"
            )
        }
      end)

    # Each step answered what it is, so the absence below is read off real
    # answers, refusals and findings.
    assert {:ok, %{data: %{"startJourney" => %{"journey" => "J-1002"}}}} = results.start

    assert {:ok, %{data: %{"submitJourney" => %{"answer" => %{"reason" => "card_printing"}}}}} =
             results.taken

    assert {:ok,
            %{
              data: %{
                "submitJourney" => %{
                  "answer" => nil,
                  "findings" => [%{"code" => "response.required"}]
                }
              }
            }} = results.findings

    for refused <- [:refused_check, :gone] do
      assert {:ok,
              %{
                data: %{"submitJourney" => nil},
                errors: [%{extensions: %{code: "NO_SUCH_JOURNEY"}}]
              }} = results[refused]
    end

    assert {:ok,
            %{
              data: %{
                "submitJourney" => %{
                  "findings" => [%{"code" => "submit.invalid_field", "field" => "responses"}]
                }
              }
            }} = results.not_an_object

    assert {:ok, %{errors: [_invalid_value]}} = results.a_list

    assert {:ok,
            %{data: %{"goBack" => %{"answer" => %{"screen" => %{"key" => "opening_hours"}}}}}} =
             results.back

    for {step, result} <- results do
      refute carries_secret?(result), "the #{step} answer carries the secret"
    end

    assert log =~ "the log is captured at debug"
    refute log =~ @secret
  end

  # Mutation: drop `"library_pin"` from the responses in submit_journey/3's
  # submit map; the row goes red on the responses the host was handed.
  test "the secret reaches the host's submit/2 untouched" do
    responses = %{"reminder_email" => "ada@example.com", "library_pin" => @secret}

    assert {:ok, %{data: %{"submitJourney" => %{"journey" => "J-1001"}}}} =
             run(
               @submit,
               submit_vars("J-1001", "patron_details", "details_submitted", responses),
               "P-1001"
             )

    assert_received {:host_called, :submit, ["J-1001", %{"responses" => handed}]}
    assert handed === responses
  end

  # Mutation: answer `Map.drop(element, ["held"])` for each element in the
  # `elements` resolver of JourneyScreen; the row goes red on the secret
  # question's held flag.
  test "a presented secret question carries held, and nothing of the response" do
    document =
      Document.admit(%{
        "schema_version" => 2,
        "id" => "patron_registration",
        "screens" => [
          %{
            "key" => "card_pin",
            "title" => "Choose a PIN",
            "elements" => [
              %{
                "type" => "secret_question",
                "key" => "library_pin",
                "label" => "Choose a PIN for your library card",
                "required" => true
              }
            ]
          }
        ]
      })

    sealed = "sealed-handle-for-the-pin"
    root = %{"context" => %{}, "responses" => %{"library_pin" => %{"sealed" => sealed}}}
    {:ok, answer} = Riddler.Journey.present(document, {:screen, "card_pin"}, root)

    result = Absinthe.run(@presented, FixtureHostSchema, context: %{answer: answer})

    assert {:ok, %{data: %{"presentedAnswer" => %{"elements" => [element]}}}} = result
    assert %{"type" => "secret_question", "key" => "library_pin", "held" => true} = element

    body = inspect(result, limit: :infinity, printable_limit: :infinity)
    refute body =~ sealed
  end

  # Mutation: a `Logger.debug(inspect(args))` at the top of
  # submit_journey/3; the row goes red on the captured log of the submit
  # that stored the PIN.
  # Mutation: in the test host's `stored_pin_screen/0`, put
  # `"value" => @stored_pin` into the secret question (a host that echoes
  # what it stored); the row goes red on the back answer carrying the PIN.
  # Mutation: drop the `"J-8001"` clause of `back/2`; the row goes red on
  # the answer's screen key.
  test "a back on a Journey whose stored responses hold a secret answers nothing of it" do
    pin = Host.stored_pin()

    {result, log} =
      with_log([level: :debug], fn ->
        # The PIN crosses the package in a submit, the host stores it, and
        # the back reads it from the host.
        run(
          @submit,
          submit_vars("J-8001", "card_pin", "pin_chosen", %{"library_pin" => pin}),
          "P-1001"
        )

        run(@back, %{"journey" => "J-8001", "screen" => "card_pin"}, "P-1001")
      end)

    # The answer is the screen that holds the question, held, so the
    # absence below is read off an answer that could have carried it.
    assert {:ok, %{data: %{"goBack" => %{"answer" => answer}}}} = result
    assert %{"screen" => %{"key" => "card_pin"}, "elements" => [element]} = answer
    assert %{"type" => "secret_question", "key" => "library_pin", "held" => true} = element

    body = inspect(result, limit: :infinity, printable_limit: :infinity)
    refute body =~ pin
    refute JSON.encode!(elem(result, 1)) =~ pin
    refute log =~ pin
  end

  # The modules every log, print and telemetry route of Elixir and Erlang
  # goes through. Read off the syntax tree, so an alias, an import, an
  # `apply/3` or a function capture names one as plainly as a call does.
  @routes [
    Logger,
    IO,
    :logger,
    :error_logger,
    :telemetry,
    :telemetry_span,
    :io,
    :dbg
  ]

  # `dbg/1` is a Kernel macro with no module to name.
  defp route_uses(source) do
    {:ok, ast} = Code.string_to_quoted(source)

    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {:__aliases__, _meta, parts} = node, acc ->
          if Enum.all?(parts, &is_atom/1),
            do: {node, [Module.concat(parts) | acc]},
            else: {node, acc}

        {:dbg, _meta, args} = node, acc when is_list(args) ->
          {node, [:dbg | acc]}

        atom, acc when is_atom(atom) and atom in @routes ->
          {atom, [atom | acc]}

        node, acc ->
          {node, acc}
      end)

    found |> Enum.filter(&(&1 in @routes)) |> Enum.uniq()
  end

  # Mutation: each route below added to a lib file in turn; the row goes
  # red naming that file and that route.
  test "the route scan names every log and telemetry route" do
    probes = [
      {"Logger.info(x)", Logger},
      {"alias Logger, as: L\nL.info(x)", Logger},
      {":logger.info(x)", :logger},
      {":error_logger.info_msg(x)", :error_logger},
      {":io.format(x)", :io},
      {":io.put_chars(x)", :io},
      {"IO.puts(x)", IO},
      {"IO.binwrite(x)", IO},
      {"IO.warn(x)", IO},
      {":telemetry.execute(a, b, c)", :telemetry},
      {"alias :telemetry, as: Events\nEvents.execute(a, b, c)", :telemetry},
      {"apply(:telemetry, :execute, [a, b, c])", :telemetry},
      {"&:telemetry.execute/3", :telemetry},
      {"dbg(x)", :dbg},
      {":dbg.tracer()", :dbg},
      {":telemetry_span.start(a, b, c)", :telemetry_span}
    ]

    for {source, route} <- probes do
      assert route in route_uses(source), "the scan misses #{inspect(source)}"
    end

    assert route_uses("Enum.map(x, & &1)") == []
  end

  # Mutation: a `:telemetry.execute([:riddler_graphql, :submit], %{}, args)`
  # in submit_journey/3; the row goes red naming that file. The same for a
  # `:logger.info/1`, an `:io.format/1`, an `IO.binwrite/1` and a call
  # through an alias of the telemetry module.
  test "the package emits no telemetry event and logs nothing of its own" do
    emitting =
      for file <- Path.wildcard("lib/**/*.ex"),
          routes = route_uses(File.read!(file)),
          routes != [],
          do: {file, routes}

    assert emitting == []
  end
end
