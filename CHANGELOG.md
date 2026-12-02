# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Entries for unreleased work are not written here directly. Each issue drops a
fragment in [`changelog.d/`](https://github.com/riddler/riddler_graphql/blob/main/changelog.d/README.md); the fragments are assembled
into a version section at release. See that README for the format and for when a
change warrants an entry at all.

## [0.2.0] 2026-12-02

A minor release: `journey`, `startJourney`, `submitJourney` and `goBack`
take an optional `supports` argument naming the sets of element types a
client draws, and `JourneyScreen` gains a nullable `hash` field, filled for a
client that names a set. A request without `supports` answers as it did in
0.1.1. The schema definition adds the argument and the field, and riddler
`~> 0.10` is the new floor.

### Added

- `JourneyScreen` has a nullable `hash: String` field, the SHA-256 digest of the screen answer as presented, its own hash left out, in lowercase hexadecimal, read from the presented answer's `"hash"`: riddler puts one on a screen answer for a client that names a set it supports, so a request without `supports` reads null, as does any host answer that carries none. A query that does not select `hash` answers as before.
- `journey`, `startJourney`, `submitJourney` and `goBack` take an optional `supports: [String!]`, the names of the sets of element types the client draws, such as `riddler.screens/2`, and the answer is fitted to them: the screen as is, the screen with each `group` and `row` the sets do not hold replaced by its children, or a `JourneyWaiting` whose `reason` is `unsupported_elements`. The sets reach a host module that exports `Riddler.Journey.Host`'s optional `present/2` through it, for the read, the screen a draft starts from and where the Journey is after a mutation; for any other host module the answers are fitted with `Riddler.Journey.fit/2`. A request without `supports`, or with an empty one, answers as it did in 0.1.1.

### Changed

- The package requires riddler `~> 0.10`, the first release that names the sets of element types a client supports.

## [0.1.1] 2026-12-01

A patch release: a draft reaches the host's draft function only under the keys
of elements the visitor has been shown that are not secret questions. The
schema definition is unchanged from 0.1.0, and riddler `~> 0.9` is still the
floor.

### Fixed

- A `draft` reaches the host's draft function only under the keys of elements the visitor has been shown that are not secret questions, so a secret question's response in a variant's candidate the screen does not yet show no longer reaches it; the function is called again for each further shown key the draft carries, so one request may call it more than once.

## [0.1.0] 2026-11-29

The first release of `riddler_graphql`, the GraphQL face of riddler. It
serves what riddler presents for one step of a Journey as Absinthe types and
fields a host imports into its own existing schema with `import_types` and
`import_fields`: the `journey` query and the `startJourney`, `submitJourney`
and `goBack` mutations. It defines no schema and no endpoint of its own and
stores nothing: the host's `Riddler.Journey.Host` module starts and steps
each Journey, and every root field asks the host's `Riddler.Journey.Access`
module before it starts or steps a Journey or returns anything of one. It
requires riddler `~> 0.9` and absinthe `~> 1.12`.

### Added

- `RiddlerGraphQL.Types.Journey` defines the `journey` query and the `startJourney`, `submitJourney` and `goBack` mutations as two objects, `:journey_queries` and `:journey_mutations`, that a host adds to its own root types with `import_fields`, each mutation answering a `JourneyPayload` of `journey`, `answer` and `findings`.
- The `journey` query takes an optional `draft: RiddlerJSON`, a visitor's unsent responses on the screen drawn: after the access check with `:present`, the host's draft function named under `config :riddler_graphql, draft: {Module, :function}` answers the screen presented again against the draft, with every secret question's response dropped first; nothing is stepped or stored, and with no draft function configured a draft is answered `DRAFT_NOT_SUPPORTED`.
- The `RiddlerJSON` scalar carries a JSON value unchanged, and the `JourneyAnswer` union of `JourneyScreen`, `JourneyWaiting` and `JourneyDone` serves what `Riddler.Journey.present/3` answers, for a host to import into its own Absinthe schema.
- A secret question's response, sent in `submitJourney`'s `responses` variable, reaches the host's `submit/2` unchanged and never comes back in a response, an error or a log line; the package logs no variable and emits no telemetry event of its own.
- `priv/riddler_graphql.graphql`, the schema definition language of the types and root fields the package adds; the file at a release tag is the contract a client generates its types from.
- The `journey` query and the `startJourney`, `submitJourney` and `goBack` mutations answer through the host's `Riddler.Journey.Host` and `Riddler.Journey.Access` modules, named under `config :riddler_graphql, host: ..., access: ...` and read at compile time; the actor is read from the Absinthe context under `:actor_key` (default `:riddler_actor`), the access check is asked before every host callback that starts or steps a Journey, and an unknown Journey and a forbidden one answer the same `NO_SUCH_JOURNEY` error.
- `JourneyFinding` types a refused submit's finding with the six keys riddler's finding schema requires, its `position` a `JourneyPosition` of `line` and `column`.
- `JourneyScopeInput` and `JourneyScope` carry a Journey's scope as a `kind` and an `id`, and `RiddlerGraphQL.Types.Scope.to_scope/1` answers what `Riddler.Journey.Scope.new/2` answers for a `JourneyScopeInput` argument, `{:error, :invalid_scope}` for a scope it refuses.
