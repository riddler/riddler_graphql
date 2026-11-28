### Added

- `JourneyFinding` types a refused submit's finding with the six keys riddler's finding schema requires, its `position` a `JourneyPosition` of `line` and `column`.
- `JourneyScopeInput` and `JourneyScope` carry a Journey's scope as a `kind` and an `id`, and `RiddlerGraphQL.Types.Scope.to_scope/1` answers what `Riddler.Journey.Scope.new/2` answers for a `JourneyScopeInput` argument, `{:error, :invalid_scope}` for a scope it refuses.
