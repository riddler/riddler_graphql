### Added

- `JourneyScreen` has a nullable `hash: String` field, the SHA-256 digest of the screen answer as presented, its own hash left out, in lowercase hexadecimal, read from the presented answer's `"hash"`: riddler puts one on a screen answer for a client that names a set it supports, so a request without `supports` reads null, as does any host answer that carries none. A query that does not select `hash` answers as before.
