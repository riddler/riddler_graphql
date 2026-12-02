### Added

- `journey`, `startJourney`, `submitJourney` and `goBack` take an optional `supports: [String!]`, the names of the sets of element types the client draws, such as `riddler.screens/2`, and the answer is fitted to them: the screen as is, the screen with each `group` and `row` the sets do not hold replaced by its children, or a `JourneyWaiting` whose `reason` is `unsupported_elements`. The sets reach a host module that exports `Riddler.Journey.Host`'s optional `present/2` through it, for the read, the screen a draft starts from and where the Journey is after a mutation; for any other host module the answers are fitted with `Riddler.Journey.fit/2`. A request without `supports`, or with an empty one, answers as it did in 0.1.1.

### Changed

- The package requires riddler `~> 0.10`, the first release that names the sets of element types a client supports.
