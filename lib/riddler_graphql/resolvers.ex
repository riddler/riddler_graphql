defmodule RiddlerGraphQL.Resolvers do
  @moduledoc false

  # The resolvers behind the root fields of `RiddlerGraphQL.Types.Journey`.
  #
  # Each one calls the host's two modules, named in the package's
  # configuration and read here at compile time, and riddler's pure
  # functions, and nothing else. `Riddler.Journey.Access.check/4` is asked
  # before every host callback that starts or steps a Journey and before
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

  @refusal %{message: "no such journey", extensions: %{code: "NO_SUCH_JOURNEY"}}
  @invalid_scope %{message: "invalid journey scope", extensions: %{code: "INVALID_JOURNEY_SCOPE"}}

  @typep result :: {:ok, map()} | {:error, map()}

  @doc false
  @spec journey(term(), %{id: String.t()}, Absinthe.Resolution.t()) :: result()
  def journey(_parent, %{id: journey}, resolution) do
    with {:ok, scope, answer} <- host(:present, [journey]),
         :ok <- check(resolution, scope, :present) do
      {:ok, answer}
    else
      {:error, :no_such_journey} -> {:error, @refusal}
    end
  end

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
