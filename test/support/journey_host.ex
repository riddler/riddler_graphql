defmodule RiddlerGraphQL.Test.Host do
  @moduledoc """
  A library's host, for the tests only: the four `Riddler.Journey.Host`
  callbacks over a fixed set of Journeys.

  Every call is sent to the calling process as `{:host_called, callback,
  args}`, so a test can assert which callbacks ran and refute the ones that
  must not. Absinthe resolves in the process that runs the document, which is
  the test's.

  The Journeys:

  - `"J-1001"`, a patron registration, scope `patron` `P-1001`, at the
    `patron_details` screen;
  - `"J-2001"`, a branch-library onboarding, scope `branch` `B-12`, at the
    `opening_hours` screen;
  - `"J-3001"`, a branch-library onboarding, scope `branch` `B-12`, which
    `present/1` answers and every other callback answers
    `{:error, :no_such_journey}`, as a Journey the host removed between the
    two calls;
  - `"J-4001"`, a patron registration, scope `patron` `P-1001`, at the
    `library_card` screen, which carries the secret question `library_pin`
    and, inside an element of a type this package does not know, the secret
    question `pin_confirm`;
  - `"J-5001"`, a patron registration, scope `patron` `P-1001`, waiting for
    the card to be printed.

  `present_draft/2` is the test host's draft function, named in
  `config/config.exs`. It answers the `opening_hours` screen with a
  `weekend_hours` question beside `opens_at` when the draft's
  `open_weekends` is `true`, answers `"J-3001"` the refusal, and answers
  every other Journey what `present/1` answers.

  `start/2` starts `"J-1002"` for the Path `patron_registration` under a
  `patron` scope, and refuses any other Path or kind.
  """

  @behaviour Riddler.Journey.Host

  alias Riddler.Finding
  alias Riddler.Journey.Scope

  @impl true
  def start(path, scope) do
    called(:start, [path, scope])

    case {path, scope} do
      {"patron_registration", %Scope{kind: "patron"}} -> {:ok, "J-1002", patron_details()}
      _other -> {:error, :no_such_journey}
    end
  end

  @impl true
  def present(journey) do
    called(:present, [journey])

    case journey do
      "J-1001" -> {:ok, scope("patron", "P-1001"), patron_details()}
      "J-2001" -> {:ok, scope("branch", "B-12"), opening_hours()}
      "J-3001" -> {:ok, scope("branch", "B-12"), opening_hours()}
      "J-4001" -> {:ok, scope("patron", "P-1001"), library_card()}
      "J-5001" -> {:ok, scope("patron", "P-1001"), card_printing()}
      _other -> {:error, :no_such_journey}
    end
  end

  @doc "The test host's draft function: the screen presented again against `draft`."
  @spec present_draft(String.t(), map()) :: {:ok, map()} | {:error, :no_such_journey}
  def present_draft(journey, draft) do
    called(:present_draft, [journey, draft])

    case {journey, draft} do
      {"J-3001", _draft} -> {:error, :no_such_journey}
      {"J-2001", %{"open_weekends" => true}} -> {:ok, opening_hours_with_weekends()}
      {"J-2001", _draft} -> {:ok, opening_hours()}
      {"J-4001", _draft} -> {:ok, library_card()}
      _other -> {:error, :no_such_journey}
    end
  end

  A

  @impl true
  def submit(journey, submit) do
    called(:submit, [journey, submit])

    case {journey, submit} do
      {"J-3001", _submit} ->
        {:error, :no_such_journey}

      {_journey, %{"responses" => %{"reminder_email" => _email}}} ->
        {:ok, %{"state" => "waiting", "reason" => "card_printing", "retry_after_ms" => 5000}}

      {_journey, %{"responses" => %{"opens_at" => _time}}} ->
        {:ok, %{"state" => "done", "result" => %{"branch" => "B-12"}}}

      _missing ->
        {:error,
         [
           %Finding{
             code: "response.required",
             message: "a required question has no response",
             element_key: "reminder_email"
           }
         ]}
    end
  end

  @impl true
  def back(journey, back_request) do
    called(:back, [journey, back_request])

    case journey do
      "J-3001" -> {:error, :no_such_journey}
      _journey -> {:ok, opening_hours()}
    end
  end

  defp called(callback, args), do: send(self(), {:host_called, callback, args})

  defp scope(kind, id) do
    {:ok, scope} = Scope.new(kind, id)
    scope
  end

  defp patron_details do
    %{
      "state" => "screen",
      "screen" => %{
        "key" => "patron_details",
        "title" => "About you",
        "elements" => [%{"type" => "text_question", "key" => "reminder_email"}],
        "diagnostics" => %{"missing_variables" => [], "undecidable_conditions" => []}
      },
      "moves" => %{"outcomes" => ["details_submitted"], "back" => false}
    }
  end

  defp library_card do
    %{
      "state" => "screen",
      "screen" => %{
        "key" => "library_card",
        "title" => "Your library card",
        "elements" => [
          %{"type" => "text_question", "key" => "card_name"},
          %{"type" => "secret_question", "key" => "library_pin", "held" => false},
          %{
            "type" => "pin_panel",
            "key" => "pin_panel",
            "elements" => [
              %{"type" => "secret_question", "key" => "pin_confirm", "held" => false}
            ]
          }
        ],
        "diagnostics" => %{"missing_variables" => [], "undecidable_conditions" => []}
      },
      "moves" => %{"outcomes" => ["card_chosen"], "back" => true}
    }
  end

  defp card_printing,
    do: %{"state" => "waiting", "reason" => "card_printing", "retry_after_ms" => 5000}

  defp opening_hours_with_weekends do
    %{
      "state" => "screen",
      "screen" => %{
        "key" => "opening_hours",
        "title" => "Opening hours",
        "elements" => [
          %{"type" => "text_question", "key" => "opens_at"},
          %{"type" => "text_question", "key" => "weekend_hours"}
        ],
        "diagnostics" => %{"missing_variables" => [], "undecidable_conditions" => []}
      },
      "moves" => %{"outcomes" => ["hours_set"], "back" => true}
    }
  end

  defp opening_hours do
    %{
      "state" => "screen",
      "screen" => %{
        "key" => "opening_hours",
        "title" => "Opening hours",
        "elements" => [%{"type" => "text_question", "key" => "opens_at"}],
        "diagnostics" => %{"missing_variables" => [], "undecidable_conditions" => []}
      },
      "moves" => %{"outcomes" => ["hours_set"], "back" => true}
    }
  end
end

defmodule RiddlerGraphQL.Test.Access do
  @moduledoc """
  A library's access module, for the tests only.

  A patron belongs to the `patron` scope of their own id. A librarian
  belongs to a `branch` scope while the branch's staff list carries them:
  `"librarian-7"` is on the staff of `B-12` until a test calls `revoke/2`,
  which takes them off it for the rest of that test's process.

  Every `allowed?/3` is sent to the calling process as
  `{:access_asked, actor, scope, operation}`, so a test can assert the
  operation each check was asked with. `allowed?/3` refuses `:submit` and
  `:back` to `"volunteer-3"`, a member of `B-12` who may only read.
  """

  @behaviour Riddler.Journey.Access

  alias Riddler.Journey.Scope

  @staff %{"B-12" => ["librarian-7", "volunteer-3"]}

  @doc "Takes `actor` off the staff of the branch `branch` for this process."
  @spec revoke(String.t(), String.t()) :: :ok
  def revoke(actor, branch) do
    Process.put({__MODULE__, :revoked}, [{actor, branch} | revoked()])
    :ok
  end

  @impl true
  def member?(patron, %Scope{kind: "patron", id: patron}), do: true

  def member?(actor, %Scope{kind: "branch", id: branch}),
    do: actor in Map.get(@staff, branch, []) and {actor, branch} not in revoked()

  def member?(_actor, _scope), do: false

  @impl true
  def scopes(actor) do
    branches =
      for {branch, staff} <- @staff, actor in staff, {actor, branch} not in revoked() do
        {:ok, scope} = Scope.new("branch", branch)
        scope
      end

    {:ok, patron} = Scope.new("patron", actor)
    [patron | branches]
  end

  @impl true
  def allowed?(actor, scope, operation) do
    send(self(), {:access_asked, actor, scope, operation})
    not (actor == "volunteer-3" and operation in [:submit, :back])
  end

  defp revoked, do: Process.get({__MODULE__, :revoked}, [])
end
