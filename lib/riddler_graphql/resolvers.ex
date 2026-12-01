defmodule RiddlerGraphQL.Resolvers do
  @moduledoc false

  # The resolvers behind the root fields of `RiddlerGraphQL.Types.Journey`.
  #
  # Each one calls the host's two modules and its optional draft function,
  # named in the package's configuration and read here at compile time, and
  # riddler's pure functions, and nothing else.
  # `Riddler.Journey.Access.check/4` is asked before every host callback that
  # starts or steps a Journey or answers a draft, and before
  # anything of an answer is returned; `present/1` is the one host call made
  # before it, since it is where a Journey's scope comes from, and its answer
  # is returned only after the check passes. A refused check and a callback
  # answering `{:error, :no_such_journey}` answer the one refusal.
  #
  # No argument, variable or answer is logged here.

  alias Riddler.Journey
  alias Riddler.Journey.Access
  alias RiddlerGraphQL.Config
  alias RiddlerGraphQL.Types.Scope

  @host Config.module!(:host, Application.compile_env(:riddler_graphql, :host))
  @access Config.module!(:access, Application.compile_env(:riddler_graphql, :access))
  @actor_key Application.compile_env(:riddler_graphql, :actor_key, :riddler_actor)
  @draft Config.function!(:draft, Application.compile_env(:riddler_graphql, :draft))

  @refusal %{message: "no such journey", extensions: %{code: "NO_SUCH_JOURNEY"}}
  @invalid_scope %{message: "invalid journey scope", extensions: %{code: "INVALID_JOURNEY_SCOPE"}}
  @draft_not_supported %{
    message: "draft not supported",
    extensions: %{code: "DRAFT_NOT_SUPPORTED"}
  }
  @draft_not_object %{message: "draft is not an object"}

  @typep result :: {:ok, map()} | {:error, map()}
  @typep draft_function :: {module(), atom()} | nil

  @doc false
  @spec journey(term(), %{required(:id) => String.t(), optional(:draft) => term()}, map()) ::
          result()
  def journey(parent, args, resolution), do: journey(parent, args, resolution, @draft)

  # The `journey` field with the draft function given rather than read from
  # the configuration, so that a build with none configured is the same code.
  # Without a draft, or with a null one, it answers what `present/1` answered
  # once the check passes. With one, the check passes first, then a draft is
  # refused where no draft function is configured or where it is not an
  # object, and only then is the host's draft function called, on a screen.
  @doc false
  @spec journey(term(), map(), map(), draft_function()) :: result()
  def journey(_parent, %{id: journey} = args, resolution, draft_function) do
    with {:ok, scope, answer} <- host(:present, [journey]),
         :ok <- check(resolution, scope, :present) do
      case Map.get(args, :draft) do
        nil -> {:ok, answer}
        draft -> present_draft(journey, answer, draft, draft_function)
      end
    else
      {:error, :no_such_journey} -> {:error, @refusal}
    end
  end

  # A draft is a read: nothing is stepped and nothing is stored. A Journey
  # that is waiting or done has no screen to present again, so it is
  # answered as the read without a draft and the host's function is not
  # called. On a screen, the host's function sees only the responses under
  # the keys of elements the visitor has been shown that are not a secret
  # question, found by presenting to a fixpoint: the keys the stored screen
  # shows first, then the keys each of the function's answers shows, until
  # an answer adds none the draft carries.
  defp present_draft(_journey, _answer, _draft, nil), do: {:error, @draft_not_supported}

  defp present_draft(_journey, _answer, draft, _function) when not is_map(draft),
    do: {:error, @draft_not_object}

  defp present_draft(journey, %{"state" => "screen", "screen" => screen}, draft, function) do
    elements = Map.get(screen, "elements")
    fixpoint(journey, draft, function, MapSet.new(shown_keys(elements)), secret_keys(elements))
  end

  defp present_draft(_journey, answer, _draft, _function), do: {:ok, answer}

  # One call of the host's function, with the draft's responses under the
  # kept keys only: the keys shown so far, less every key a secret question
  # carried on any screen seen so far. The call is made again only when its
  # answer, a screen, changes the kept keys.
  #
  # It ends. The kept keys are always among the draft's own keys. A key joins
  # them only when a screen shows it and no screen seen has carried it as a
  # secret question, and it leaves them only when a screen carries it as one;
  # the secret keys only grow, so a key that left never comes back. Each key
  # of the draft therefore joins once and leaves once at most, and the
  # function is called at most twice per key of the draft plus once. Under
  # riddler's rule that a key is used once in a document, no shown key is
  # ever a secret question's, nothing leaves, and the calls are at most one
  # per draft key that a screen shows, plus one.
  #
  # It only narrows. The secret keys start with every secret question's key
  # the stored screen carries, so every call's draft is a part of the draft
  # with those keys dropped, which is all the function was ever given, and a
  # key no screen has shown never reaches it.
  defp fixpoint(journey, draft, {module, name} = function, shown, secret) do
    kept = kept(draft, shown, secret)

    case apply(module, name, [journey, Map.take(draft, MapSet.to_list(kept))]) do
      {:ok, %{"state" => "screen", "screen" => screen} = answer} ->
        elements = Map.get(screen, "elements")
        shown = MapSet.union(shown, MapSet.new(shown_keys(elements)))
        secret = secret ++ secret_keys(elements)

        if MapSet.equal?(kept(draft, shown, secret), kept),
          do: {:ok, answer},
          else: fixpoint(journey, draft, function, shown, secret)

      {:ok, answer} ->
        {:ok, answer}

      {:error, :no_such_journey} ->
        {:error, @refusal}
    end
  end

  defp kept(draft, shown, secret) do
    draft
    |> Map.keys()
    |> MapSet.new()
    |> MapSet.intersection(shown)
    |> MapSet.difference(MapSet.new(secret))
  end

  # The keys of the elements, and of any elements an element carries, so a
  # type a later riddler nests is walked too.
  defp shown_keys(elements) when is_list(elements), do: Enum.flat_map(elements, &shown_key/1)
  defp shown_keys(_none), do: []

  defp shown_key(element) when is_map(element) do
    own = if is_binary(element["key"]), do: [element["key"]], else: []
    own ++ shown_keys(Map.get(element, "elements"))
  end

  defp shown_key(_element), do: []

  # The keys of the secret questions among the elements, and among any
  # elements an element carries, so a type a later riddler nests is walked
  # too.
  defp secret_keys(elements) when is_list(elements), do: Enum.flat_map(elements, &secret_key/1)
  defp secret_keys(_none), do: []

  defp secret_key(%{"type" => "secret_question", "key" => key}), do: [key]
  defp secret_key(%{"elements" => elements}), do: secret_keys(elements)
  defp secret_key(_element), do: []

  @doc false
  @spec start_journey(term(), %{path: String.t(), scope: map()}, Absinthe.Resolution.t()) ::
          result()
  def start_journey(_parent, %{path: path, scope: input}, resolution) do
    with {:ok, scope} <- Scope.to_scope(input),
         :ok <- check(resolution, scope, :present),
         {:ok, journey, answer} <- host(:start, [path, scope]) do
      {:ok, %{journey: journey, answer: answer, findings: []}}
    else
      {:error, :invalid_scope} -> {:error, @invalid_scope}
      {:error, :no_such_journey} -> {:error, @refusal}
    end
  end

  @doc false
  @spec submit_journey(term(), map(), Absinthe.Resolution.t()) :: result()
  def submit_journey(_parent, %{journey: journey} = args, resolution) do
    submit = %{
      "screen" => args.screen,
      "outcome" => args.outcome,
      "responses" => args.responses
    }

    step(journey, :submit, submit, resolution)
  end

  @doc false
  @spec go_back(term(), %{journey: String.t(), screen: String.t()}, Absinthe.Resolution.t()) ::
          result()
  def go_back(_parent, %{journey: journey, screen: screen}, resolution) do
    step(journey, :back, %{"screen" => screen, "back" => true}, resolution)
  end

  # A submit or a back: the scope from `present/1`, the check, then the
  # request decoded by riddler's own submit decoder, then the host's
  # callback. The check comes before the request's shape is read, so an
  # actor the check refuses is answered the refusal and never a finding.
  defp step(journey, operation, request, resolution) do
    with {:ok, scope, _answer} <- host(:present, [journey]),
         :ok <- check(resolution, scope, operation),
         {:ok, decoded} <- Journey.decode_submit(request),
         {:ok, answer} <- host(operation, [journey, decoded]) do
      {:ok, %{journey: journey, answer: answer, findings: []}}
    else
      {:error, :no_such_journey} -> {:error, @refusal}
      {:error, findings} when is_list(findings) -> {:ok, findings_payload(journey, findings)}
    end
  end

  defp findings_payload(journey, findings),
    do: %{journey: journey, answer: nil, findings: findings}

  # The actor is the host's value under its key in the Absinthe context; it
  # is passed to the check and never read here.
  defp check(%{context: context}, scope, operation),
    do: Access.check(@access, Map.get(context, @actor_key), scope, operation)

  # A call to one of the host module's callbacks. The host module belongs to
  # the host's application, which compiles after this package and is not in
  # its analysis, so the call is made by name rather than written as a remote
  # call the compiler and Dialyzer would look up.
  defp host(callback, args), do: apply(@host, callback, args)
end
