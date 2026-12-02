defmodule RiddlerGraphQL.Types.Answer do
  @moduledoc """
  The `JourneyAnswer` union: what a client reads when it asks where a Journey
  is.

  A host imports these types into its own schema with
  `import_types RiddlerGraphQL.Types.Answer`, beside
  `import_types RiddlerGraphQL.Types.JSON`, whose `RiddlerJSON` scalar they
  use. Each type reads the string-keyed map `Riddler.Journey.present/3`
  answers, and the union resolves by that map's `"state"`:

  | `"state"` | Type | Fields |
  |---|---|---|
  | `"screen"` | `JourneyScreen` | `screen` (`JourneyScreenInfo`: `key`, `title`), `elements: RiddlerJSON!`, `moves` (`JourneyMoves`: `outcomes`, `back`), `progress` (`JourneyProgress`: `step`, `of`), `hash` |
  | `"waiting"` | `JourneyWaiting` | `reason`, `retryAfterMs` |
  | `"done"` | `JourneyDone` | `result: RiddlerJSON` |

  `title` is null where the document wrote none; `progress` is null where the
  host supplied none; `hash`, `reason`, `retryAfterMs` and `result` are null
  where the answer carries none. riddler puts a `"hash"` on a screen answer
  only for a client that names a set it supports, so a request without
  `supports` reads a null `hash`. The screen's resolution diagnostics are on
  no type: they describe the document and the root, which are the host's,
  and the host reads them from the answer its own call returned.
  """

  use Absinthe.Schema.Notation

  alias Absinthe.Middleware.MapGet

  union :journey_answer do
    description("Where a Journey is for the visitor: a screen, waiting or done.")

    types([:journey_screen, :journey_waiting, :journey_done])

    resolve_type(fn
      %{"state" => "screen"}, _resolution -> :journey_screen
      %{"state" => "waiting"}, _resolution -> :journey_waiting
      %{"state" => "done"}, _resolution -> :journey_done
      _other, _resolution -> nil
    end)
  end

  object :journey_screen do
    description("A screen for the visitor to fill in and submit.")

    field :screen, non_null(:journey_screen_info) do
      middleware(MapGet, "screen")
    end

    field :elements, non_null(:riddler_json) do
      description(
        "The elements the visitor is shown, in document order, as the presented answer carries them."
      )

      resolve(fn answer, _args, _resolution ->
        {:ok, get_in(answer, ["screen", "elements"])}
      end)
    end

    field :moves, non_null(:journey_moves) do
      middleware(MapGet, "moves")
    end

    field :progress, :journey_progress do
      description(
        "How far through the Journey the visitor is; null where the host supplied none."
      )

      middleware(MapGet, "progress")
    end

    field :hash, :string do
      description(
        "The SHA-256 digest of the screen answer as presented, its own hash left out, in lowercase hexadecimal, which riddler puts on a screen answer for a client that names a set it supports; null where the answer carries none."
      )

      middleware(MapGet, "hash")
    end
  end

  object :journey_screen_info do
    description("The screen's key and title.")

    field :key, non_null(:string) do
      middleware(MapGet, "key")
    end

    field :title, :string do
      description("The screen's title as the document wrote it; null where it wrote none.")
      middleware(MapGet, "title")
    end
  end

  object :journey_moves do
    description("What a client may submit from the screen.")

    field :outcomes, non_null(list_of(non_null(:string))) do
      description("The outcome of each shown button, in document order.")
      middleware(MapGet, "outcomes")
    end

    field :back, non_null(:boolean) do
      description("Whether the host lets the visitor go back from this screen.")
      middleware(MapGet, "back")
    end
  end

  object :journey_progress do
    description("Step `step` of `of`, as the host supplied it.")

    field :step, non_null(:integer) do
      middleware(MapGet, "step")
    end

    field :of, non_null(:integer) do
      middleware(MapGet, "of")
    end
  end

  object :journey_waiting do
    description("The host's execution is waiting; the client asks again later.")

    field :reason, :string do
      description("Why the execution is waiting, as the host said it.")
      middleware(MapGet, "reason")
    end

    field :retry_after_ms, :integer do
      description(
        "How long the host suggests a client waits before asking again, in milliseconds."
      )

      middleware(MapGet, "retry_after_ms")
    end
  end

  object :journey_done do
    description("The Journey is finished.")

    field :result, :riddler_json do
      description("The host's result, carried whole and never read.")
      middleware(MapGet, "result")
    end
  end
end
