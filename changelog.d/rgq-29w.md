### Added

- The `journey` query takes an optional `draft: RiddlerJSON`, a visitor's unsent responses on the screen drawn: after the access check with `:present`, the host's draft function named under `config :riddler_graphql, draft: {Module, :function}` answers the screen presented again against the draft, with every secret question's response dropped first; nothing is stepped or stored, and with no draft function configured a draft is answered `DRAFT_NOT_SUPPORTED`.
