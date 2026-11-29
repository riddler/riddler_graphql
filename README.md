# RiddlerGraphQL

RiddlerGraphQL gives a host Absinthe types and fields for serving
[Riddler](https://hex.pm/packages/riddler) Journeys over GraphQL. Riddler
answers what one visitor sees at one step of a Journey; this package will
expose that answer as GraphQL types a host imports into its own existing
schema. It defines no schema and no endpoint of its own.

## Why RiddlerGraphQL

A host that serves a Journey over GraphQL would otherwise write the same
types for every screen, question and finding, and keep them in step with
Riddler's vocabulary by hand. Putting those types in one package keeps a
patron-registration screen shaped the same wherever it is served, and keeps
the host to what is its own: the schema, the transport, who may see a Journey
and what happens when a visitor submits.

This version is a scaffold. It defines no types or fields yet, and the package
stays at 0.0.0 until its first release.

## Installation

Add `riddler_graphql` to the dependencies in your `mix.exs`:

```elixir
def deps do
  [
    {:riddler_graphql, "~> 0.0.0"}
  ]
end
```

> **Pre-1.0.** The public API is still moving, and a minor version may break
> it. Pinning to an exact minor - `~> X.Y.0` - is the recommended way to
> consume the package until 1.0.

## Basic usage

There is nothing to call yet. Fetching the package and compiling it is the
whole of what it does at this version:

```bash
mix deps.get
mix compile
```

The first release will let a host import types into its own Absinthe schema
and serve a patron registration screen from the answer Riddler gives for one
step of a Journey.

## The schema file

`priv/riddler_graphql.graphql` is the package's schema in the GraphQL schema
definition language: the types and root fields the package adds, printed
from a schema that imports them and nothing else, so it names no type of a
host's. The file at a release tag is the client contract: a client generates
its types from the file at the tag of the version its host depends on.

The file is regenerated from the package's types with:

```bash
MIX_ENV=test mix absinthe.schema.sdl --schema RiddlerGraphQL.Test.PackageSchema priv/riddler_graphql.graphql
```

The quality gate fails when the committed file and the types differ. Two
additions are not a break, and a later release may make either: an optional
argument on an existing field, and a nullable field on an existing type.

## Documentation

- Look up
  - [The changelog](https://hexdocs.pm/riddler_graphql/changelog.html): what changed in each version.
  - [Riddler](https://hexdocs.pm/riddler): the package whose answers this one serves.
  - [Absinthe](https://hexdocs.pm/absinthe): the GraphQL engine a host's schema runs on.

## Compatibility

RiddlerGraphQL needs Elixir 1.18 or later (`elixir: "~> 1.18"`). It has two
runtime dependencies: [riddler](https://hex.pm/packages/riddler) `~> 0.9`,
which presents each step of a Journey, and
[absinthe](https://hex.pm/packages/absinthe) `~> 1.12`, the GraphQL engine.
Nothing in the statifier family is a dependency: a host wires its execution
engine to this package, never the reverse.

## License

MIT. See [LICENSE](https://github.com/riddler/riddler_graphql/blob/main/LICENSE).
