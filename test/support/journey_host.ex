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
    the card to be printed;
  - `"J-6001"`, a patron registration, scope `patron` `P-1001`, at the
    `card_delivery` screen, whose variant shows a printed card's
    `mailing_address` under the stored responses and, when `card_kind` is
    `"digital"`, a digital card's secret question `card_pin` in its place;
  - `"J-7001"`, a branch-library onboarding, scope `branch` `B-12`, at the
    `opening_days` screen, which shows `open_monday` and one more weekday
    for each response a draft carries;
  - `"J-8001"`, a patron registration, scope `patron` `P-1001`, at the
    `card_pin` screen, whose stored responses hold the patron's PIN
    (`stored_pin/0`, or the PIN a submit to it carried): `back/2` answers the screen that holds the PIN as
    riddler draws it over those responses, so the answer carries the
    question and that it is held, and nothing of the PIN.

  `present_draft/2` is the test host's draft function, named in
  `config/config.exs`. It answers the `opening_hours` screen with a
  `weekend_hours` question beside `opens_at` and `open_weekends` when the
  draft's `open_weekends` is `true`; the `card_delivery` screen with
  `card_pin` when the draft's `card_kind` is `"digital"`, and the card
  printing wait when it is `"later"`; the `opening_days` screen with as
  many weekdays as the draft carries responses, plus one; `"J-3001"` the
  refusal; and every other Journey what `present/1` answers.

  `start/2` starts `"J-1002"` for the Path `patron_registration` under a
  `patron` scope, and refuses any other Path or kind.
  """

  @behaviour Riddler.Journey.Host

  alias Riddler.Finding
  alias Riddler.Journey.Scope
  alias Riddler.Screens.Document

  # A sealed handle, as a host stores a secret question's response.
  @stored_pin "8c41-library-pin-stored-never-echoed"

  @doc "The PIN `\"J-8001\"` holds among its stored responses."
  @spec stored_pin() :: String.t()
  def stored_pin, do: @stored_pin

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
      "J-6001" -> {:ok, scope("patron", "P-1001"), card_delivery(:printed)}
      other -> present_more(other)
    end
  end

  defp present_more("J-7001"), do: {:ok, scope("branch", "B-12"), opening_days(1)}
  defp present_more("J-8001"), do: {:ok, scope("patron", "P-1001"), stored_pin_screen()}
  defp present_more(_other), do: {:error, :no_such_journey}

  @doc "The test host's draft function: the screen presented again against `draft`."
  @spec present_draft(String.t(), map()) :: {:ok, map()} | {:error, :no_such_journey}
  def present_draft(journey, draft) do
    called(:present_draft, [journey, draft])

    case {journey, draft} do
      {"J-3001", _draft} -> {:error, :no_such_journey}
      {"J-2001", %{"open_weekends" => true}} -> {:ok, opening_hours_with_weekends()}
      {"J-2001", _draft} -> {:ok, opening_hours()}
      {"J-4001", _draft} -> {:ok, library_card()}
      {"J-6001", draft} -> {:ok, card_delivery_draft(draft)}
      {"J-7001", draft} -> {:ok, opening_days(map_size(draft) + 1)}
      _other -> {:error, :no_such_journey}
    end
  end

  @impl true
  def submit(journey, submit) do
    called(:submit, [journey, submit])

    case {journey, submit} do
      {"J-3001", _submit} ->
        {:error, :no_such_journey}

      {"J-8001", %{"responses" => %{"library_pin" => pin}}} ->
        Process.put({__MODULE__, :stored_pin}, pin)
        {:ok, %{"state" => "waiting", "reason" => "card_printing", "retry_after_ms" => 5000}}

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
      "J-8001" -> {:ok, stored_pin_screen()}
      _journey -> {:ok, opening_hours()}
    end
  end

  # The screen that holds the PIN, drawn by riddler over stored responses
  # that carry it: riddler answers the question held and nothing of the
  # response.
  defp stored_pin_screen do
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

    stored = Process.get({__MODULE__, :stored_pin}, @stored_pin)
    root = %{"context" => %{}, "responses" => %{"library_pin" => %{"sealed" => stored}}}
    {:ok, answer} = Riddler.Journey.present(document, {:screen, "card_pin"}, root)
    Map.put(answer, "moves", %{"outcomes" => ["pin_chosen"], "back" => true})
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

  defp card_delivery_draft(%{"card_kind" => "digital"}), do: card_delivery(:digital)
  defp card_delivery_draft(%{"card_kind" => "later"}), do: card_printing()
  defp card_delivery_draft(_draft), do: card_delivery(:printed)

  # The printed card's candidate wins under the stored responses; the
  # digital card's, which asks for a PIN, wins when `card_kind` is
  # `"digital"`. Each is shown in the variant's place, as riddler presents
  # a variant's winner.
  defp card_delivery(candidate) do
    winner =
      case candidate do
        :printed -> %{"type" => "text_question", "key" => "mailing_address"}
        :digital -> %{"type" => "secret_question", "key" => "card_pin", "held" => false}
      end

    %{
      "state" => "screen",
      "screen" => %{
        "key" => "card_delivery",
        "title" => "Your card",
        "elements" => [%{"type" => "choice_question", "key" => "card_kind"}, winner],
        "diagnostics" => %{"missing_variables" => [], "undecidable_conditions" => []}
      },
      "moves" => %{"outcomes" => ["card_chosen"], "back" => true}
    }
  end

  @weekdays ~w(monday tuesday wednesday thursday friday saturday sunday)

  defp opening_days(count) do
    %{
      "state" => "screen",
      "screen" => %{
        "key" => "opening_days",
        "title" => "Opening days",
        "elements" =>
          for day <- Enum.take(@weekdays, count) do
            %{"type" => "boolean_question", "key" => "open_" <> day}
          end,
        "diagnostics" => %{"missing_variables" => [], "undecidable_conditions" => []}
      },
      "moves" => %{"outcomes" => ["days_set"], "back" => true}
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
          %{"type" => "boolean_question", "key" => "open_weekends"},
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
        "elements" => [
          %{"type" => "text_question", "key" => "opens_at"},
          %{"type" => "boolean_question", "key" => "open_weekends"}
        ],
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
