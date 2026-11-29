### Added

- A secret question's response, sent in `submitJourney`'s `responses` variable, reaches the host's `submit/2` unchanged and never comes back in a response, an error or a log line; the package logs no variable and emits no telemetry event of its own.
