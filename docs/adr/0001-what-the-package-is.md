# ADR-0001: RiddlerGraphQL is types and fields a host imports into its own schema, behind the host's access check, and calls nothing but the host

Status: accepted (2026-11-30, riddler_graphql 0.1.0)

That the package is types and fields a host pulls into its own existing
schema, never a schema or an endpoint of its own, was ruled by the
operator, 2026-11-27 ("I want to make sure the riddler graphql is setup to
be included in a host's existing GQL schema"). So were, the same day: that a
finding is a typed object with its six fixed keys; that a client starts a
Journey with its own `startJourney` mutation, naming the scope; that going
back is its own `goBack` mutation beside `submitJourney`; that the host's
own plug puts its signed-in actor in the Absinthe context and that the host
names its modules in the package's configuration, read at compile time; that
this release has no subscription and polling is the contract; and that the
`journey` query takes an optional draft in this release. The type-name rule,
the scalar's name, `diagnostics` staying off the wire, the committed schema
file, the dependency floors, `progress` on the screen type and nothing
reserved for a later argument were settled on 2026-11-28, for the reasons
each Decision below gives. The package's name, its module namespace
`RiddlerGraphQL` and its beads prefix were ruled by the operator,
2026-11-27.

This record is written before any type, field or resolver it describes. The
code half is separate requests, and nothing below is citable from `lib/`
until they land, so what they add is named here as a decision, not cited.
Every cite of this repository is read at `28e8ff0`. Every cite of riddler is
of the riddler-ex repository at the tag `v0.9.0` (`fde4a57`), the commit
published on Hex as riddler 0.9.0. A cite of another repository's record
carries that repository's beads prefix: `rd-ADR-0005` is riddler's ADR-0005,
<https://github.com/riddler/riddler-ex/blob/v0.9.0/docs/adr/0005-journey-presented-as-data.md>,
and `rlv-ADR-0001` is riddler_live_view's ADR-0001,
<https://github.com/riddler/riddler_live_view/blob/v0.2.0/docs/adr/0001-what-the-package-is.md>,
read at its tag `v0.2.0` (`ec5aa2b`).

In this record an element is always a child of a screen, as riddler's
records use the word. A GraphQL type is called a type, and a field of the
host's root query or mutation type is called a root field.

## Context

**Riddler answers what one visitor sees at one step of a Journey, as
data.** `Riddler.Journey.present/3` answers a string-keyed map whose
`"state"` is `"screen"`, `"waiting"` or `"done"`: a screen state carries the
resolved `"screen"` (`"key"`, `"title"`, `"elements"`, `"diagnostics"`),
its `"moves"` (`"outcomes"`, `"back"`) and, where the host supplied it,
`"progress"` (`"step"`, `"of"`); a waiting state carries `"reason"` and
`"retry_after_ms"` where the host supplied them; a done state carries
`"result"` where the host supplied one (the `Riddler.Journey` moduledoc,
"The status"; `priv/schemas/presented-answer.schema.json`). What a client
sends back is a submit, `"screen"`, `"outcome"` and `"responses"`, or a back
request, `"screen"` and `"back"` true, and `Riddler.Journey.decode_submit/1`
tells the two apart (its documentation; `priv/schemas/submit.schema.json`).
A finding is the data form of a `Riddler.Finding`, every one of its six keys
present: `code`, `message`, `field`, `element_key`, `position` and
`author_message` (`priv/schemas/finding.schema.json`, its `required` list).

**Riddler states the contract a renderer drives a host through.**
`Riddler.Journey.Host` names four callbacks, `start/2`, `present/1`,
`submit/2` and `back/2`, and `Riddler.Journey.Access` names the host's
membership callbacks and the pure `check/4` a renderer asks, whose refusal
is `{:error, :no_such_journey}` for a Journey that does not exist and for one
the actor may not see alike (the moduledocs of both). The Host moduledoc,
"What a renderer asks, and when", says when the check is asked: before a
start, with `:present` and the scope the Journey is to be started under; on
mount, with `:present`, after `present/1` and before anything of the answer
is shown; on every submit, with `:submit`; on every back, with `:back`. It
says riddler "renders nothing and sees no renderer, so it cannot enforce the
order".

**The transport is left open.** rd-ADR-0005 leaves how an answer reaches a
client open (its Decision 6, "What this package does not own", "The
transport"), and its Amendment of 2026-11-23, "What this does not decide",
leaves open "how a renderer reaches a host that is not in the same
application, and how a refusal or a finding crosses it", and streaming.
rlv-ADR-0001 decides one transport, a LiveView component in the host's own
application. A client that is not a LiveView page, such as a mobile app,
needs the same answer over an API.

**A host serving it over GraphQL would write the same types each time.**
Every host that serves a patron registration over GraphQL would write a type
for each state, a scalar for the elements, a finding type and the root
fields, and keep them in step with riddler by hand. A host that already has
a GraphQL schema of its own wants those types in that schema, beside its own
fields, not a second endpoint.

**The repository is a scaffold.** `lib/riddler_graphql.ex` at `28e8ff0`
holds a moduledoc and nothing else, and `mix.exs` at `28e8ff0` lists two
runtime dependencies in `deps/0`, `riddler` and `absinthe`.

## Decision

### 1. The package is types and fields a host imports into its own schema

`riddler_graphql` is one hex package whose modules sit under
`RiddlerGraphQL`. It ships Absinthe types, and objects of root fields, that a
host pulls into its own existing schema with `import_types` and
`import_fields`. It ships no schema module, no plug, no router and no
endpoint in `lib/`, and serves nothing itself: the schema, the transport,
the route and the request pipeline are the host's. A schema module that
imports the package exists only under `test/`, as the fixture host schema,
and in the mix task that prints the committed schema file (Decision 10).

The package's root fields come in two objects, one of query fields and one
of mutation fields, so that a host imports each into its own root query and
root mutation type beside its own fields, and one GraphQL request may select
a host field and a package field together.

### 2. Every type the package adds is named `Journey...`, and its one scalar is `RiddlerJSON`

Absinthe cannot rename an imported type, so a name the package adds is a
name the host's schema cannot also use. Every type the package adds, object,
union, input or enum, has a name that starts with `Journey`; its one scalar
is `RiddlerJSON`. There is no configurable prefix in this release. The
fixture host schema carries types of its own named `JSON`, `Screen` and
`Finding`, so a package name that collides with a common host name fails the
gate rather than a host.

### 3. The answer is a union of a screen, a waiting and a done type

`JourneyAnswer` is a union of three object types, resolved by the answer's
`"state"`:

| `"state"` | Type | Fields |
|---|---|---|
| `"screen"` | `JourneyScreen` | `screen`, an object of `key` and `title`; `elements: RiddlerJSON!`; `moves`, an object of `outcomes` and `back`; `progress`, an object of `step` and `of`, nullable |
| `"waiting"` | `JourneyWaiting` | `reason`, a string; `retryAfterMs`, an integer; the nullability of each is open ("What this does not decide") |
| `"done"` | `JourneyDone` | `result`, a `RiddlerJSON` value; its nullability is open ("What this does not decide") |

`title` is nullable, as the presented answer's schema allows a null title.
`progress` is null exactly when the answer carries no `"progress"`, which is
when the host supplied none. No document version is on the wire: the
presented answer is the same for a document of either schema version.

### 4. What crosses as one JSON scalar, and what is typed

`RiddlerJSON` carries any JSON value, unchanged in either direction. Four
things cross in it: a screen's `elements`, a done state's `result`, a
submit's `responses` and a draft (Decision 7). Elements cross as JSON
because riddler's element kinds grow release by release and a host may
carry kinds of its own; a client reads each element's `"type"` and follows
the fallback the presented answer's schema states for a type it does not
know ("does not render that element and does not let the visitor submit that
screen from it").

A finding is typed, because findings do not grow the way element types do:
`JourneyFinding` has the six keys riddler's finding schema requires, in
GraphQL's spelling, and the schema checks them for the client.

| Finding key | `JourneyFinding` field | Null |
|---|---|---|
| `code` | `code` | never |
| `message` | `message` | never |
| `field` | `field` | where riddler's is null |
| `element_key` | `elementKey` | where riddler's is null |
| `position` | `position`, an object of `line` and `column` | where riddler's is null |
| `author_message` | `authorMessage` | where riddler's is null |

A scope is typed too: `JourneyScopeInput`, the scope a client names, and
`JourneyScope`, each of `kind` and `id`, the two strings of a
`Riddler.Journey.Scope`.

### 5. The resolution diagnostics never cross

A presented screen carries `"diagnostics"`, the report of resolving it
(the `Riddler.Journey` documentation of `present/3`). No package type has a
field for it, and nothing of it reaches a client: it describes the document
and the root, which are the host's, and the host reads it from the answer
its own `present/1` returned.

### 6. The root fields

The query fields:

- `journey(id: ID!): JourneyAnswer`, where the Journey named `id` is; and,
  with the optional `draft` argument, the screen presented again against the
  visitor's unsent responses (Decision 7).

The mutation fields, each answering a payload of `journey`, the host's name
for the Journey, `answer`, a `JourneyAnswer`, and `findings`, a list of
`JourneyFinding`:

- `startJourney(path: ID!, scope: JourneyScopeInput!)` starts a Journey of
  the Path named `path` under the scope the client names.
- `submitJourney(journey: ID!, screen: String!, outcome: String!,
  responses: RiddlerJSON)` hands the host a submit.
- `goBack(journey: ID!, screen: String!)` hands the host a back request.

Submit and back are two mutations because they are the two shapes
`Riddler.Journey.decode_submit/1` answers, and GraphQL has no input union. A
submit's arguments are put together as riddler's submit and a back's as
riddler's back request, and each passes through `decode_submit/1` before the
host sees it. A submit or a back that riddler or the host refuses with
findings answers them in `findings`, with no `answer`; a mutation the host
takes answers `findings` empty.

### 7. The draft

The `journey` query's optional `draft: RiddlerJSON` argument carries the
visitor's unsent responses on the screen drawn, so that an element whose
condition reads a response on the same screen can be shown before a submit,
as rlv-ADR-0001's Amendment of 2026-11-27 does for a LiveView page. It is
served by an optional function the host names beside its two modules. It is
a read: it is checked with `:present` (Decision 8), it steps nothing, and
its answer is a screen the client draws in place of the one it has. A
response under the key of a secret question the presented screen carries is
dropped from the draft before the host's function is called, so a secret
reaches the host only by a submit. With no such function configured, the
argument is refused by name.

### 8. The host decides, every time, and is refused one way

The package's resolvers call the host's two modules and nothing else of the
host's: `Riddler.Journey.Host` and `Riddler.Journey.Access`, and the
optional draft function of Decision 7. Besides them they call riddler's
pure functions: `Riddler.Journey.Access.check/4`, `Riddler.Journey.Scope.new/2`
and `Riddler.Journey.decode_submit/1`.

**Where the host names them.** The host names its host module and its
access module in the package's application configuration, read at compile
time. A schema that imports the package's fields with no access module
configured, or no host module, does not compile: a missing module is the
host's wiring defect, raised where the host builds, and never an answer a
visitor sees.

**Who is asking.** The actor is read from the Absinthe context under a key
the host names in the same configuration, `:riddler_actor` when it names
none. The host's own plug puts its signed-in person there; the package reads
the actor from nowhere else and passes it to `check/4` without reading it.
The `context` root a screen is resolved against is the host's, built by the
host's own modules; no argument of a package field reaches it.

**When the check is asked.** `check/4` is asked before every host callback
that starts or steps a Journey or answers a draft, and before anything of an
answer is returned. `present/1` is the one host call made before a check,
since it is where the Journey's scope comes from, and it starts and steps
nothing; its answer is returned only after the check passes:

| Root field | Before the check | Operation, with the scope | Then |
|---|---|---|---|
| `startJourney` | the scope built with `Riddler.Journey.Scope.new/2` from the input | `:present`, the scope the Journey is to start under | `start/2`, which checks the scope's kind against its Path record |
| `journey` | `present/1` | `:present` | the answer is returned |
| `journey` with `draft` | `present/1` | `:present` | the host's draft function |
| `submitJourney` | `present/1` | `:submit` | `decode_submit/1`, then `submit/2` |
| `goBack` | `present/1` | `:back` | `decode_submit/1`, then `back/2` |

It is asked on every call rather than once, because whether an actor belongs
to a scope is the host's and can change while a Journey is open. The check
comes before the submit's shape is read, so an actor the check refuses is
answered the refusal and never a finding.

**One refusal.** A refused check, and a host callback that answers
`{:error, :no_such_journey}`, answer the same single GraphQL error, byte for
byte, for a Journey that does not exist and for one the actor may not see;
`startJourney` answers it for a Path the host does not have and for a scope
of the wrong kind too, as `start/2` does. A refusal therefore tells the
asker nothing about which Journeys exist. No host callback that would start
or step a Journey is called after a refusal.

**No secret value is echoed.** A secret question's response crosses only as
a mutation argument and reaches the host's `submit/2` as the client sent it;
the host seals it. No value of it appears in any response, error, log line
or telemetry the package emits, and a presented secret question carries
`held`, never a value, as riddler presents it. The package logs no argument
and no variable.

### 9. No subscription in this release; polling is the contract

This release has no subscription. A `JourneyWaiting` answer's `retryAfterMs`,
where the host supplied it, is the milliseconds the host suggests a client
waits before it asks `journey` again; a client polls `journey` until the
answer is a screen or done.

### 10. The committed schema file is the client contract

The package commits its schema in the GraphQL schema definition language at
`priv/riddler_graphql.graphql`, printed by a mix task from a schema that
imports the package's types and fields and nothing else. The gate fails
when the committed file and the types disagree. A client generates from
that file at a released version's tag.

Two additions are not a break, and a later release may make either without
one: an optional argument on an existing field, and a nullable field on an
existing type. Nothing is reserved in this release for an argument a later
release adds.

### 11. The dependencies

The runtime dependencies are `absinthe` (`~> 1.12`) and `riddler`
(`~> 0.9`), on Elixir `~> 1.18`, and no others: no statifier package, no
`riddler_live_view`, no `absinthe_plug` and no `absinthe_phoenix`. The
package keeps no store, starts no process and steps no Journey: a host wires
its execution engine to this package through `Riddler.Journey.Host`, not the
reverse, and the day that changes is a record before it is a dependency
(`CLAUDE.md` at `28e8ff0`, "What this project is").

## Consequences

- A host adds two `import_types` lines and two `import_fields` lines to the
  schema it already has, names its host module, its access module and, if it
  likes, its actor key in configuration, and puts its signed-in actor in the
  Absinthe context with its own plug. It writes no type for a screen, a
  finding or a scope.
- A host that already renders Journeys with riddler_live_view serves them
  over GraphQL through the same two modules; neither package depends on the
  other.
- A host with a type of its own named `Journey...` or a scalar named
  `RiddlerJSON` cannot import the package without renaming its own.
- An element kind riddler adds, or a host's own, reaches a client as JSON
  with no change to this package's types; a client that does not know it
  follows riddler's fallback.
- Every root field costs one access check before the host acts, and a
  submit, a back and a draft cost a `present/1` for the scope too.
- A waiting Journey costs a client one `journey` query per poll.
- A forgotten access module is a compile error in the host's build, not a
  Journey shown to everyone.

## Typespecs and worked example

This record names no Elixir types: the modules, the configuration keys and
the resolvers are the code half's, written against the decisions above.
riddler's typespecs for the scope, the two behaviours and the presented
answer are in rd-ADR-0005's Amendment of 2026-11-23 and the documentation of
`Riddler.Journey`. The GraphQL surface is the tables of Decisions 3, 4 and 6;
the committed schema file of Decision 10 is its exact form once the code
lands.

**Patron registration.** The library's host has its own schema, with its own
`Book` and `Patron` types. It imports the package's types and fields, names
`Library.RegistrationHost` and `Library.PatronAccess` in the package's
configuration, and its plug puts the signed-in patron id, `"P-1001"`, in the
context under `:riddler_actor`. The patron's app starts a registration:

```graphql
mutation {
  startJourney(path: "patron_registration",
               scope: {kind: "patron", id: "P-1001"}) {
    journey
    answer {
      ... on JourneyScreen {
        screen { key title }
        elements
        moves { outcomes back }
      }
    }
    findings { code message elementKey }
  }
}
```

The resolver asks `check/4` with `:present` and the scope
`{"patron", "P-1001"}`, gets `:ok`, and calls `start/2`. The payload names
the Journey and carries the screen `patron_details`, titled "Get your library
card", with its `elements` as JSON and `moves` listing `details_submitted`.
The patron enters an email for due-date reminders and presses Continue:

```graphql
mutation {
  submitJourney(journey: "J-77", screen: "patron_details",
                outcome: "details_submitted",
                responses: {reminder_email: "ada@example.com"}) {
    answer { ... on JourneyWaiting { reason retryAfterMs } }
    findings { code field elementKey }
  }
}
```

The resolver calls `present/1` for the scope, asks `check/4` with `:submit`,
and hands the host the submit `decode_submit/1` answers. The host's engine
waits on the card number, and the answer is `JourneyWaiting` with `reason`
`card_number_pending` and `retryAfterMs` `5000`. The app asks
`journey(id: "J-77")` again after five seconds, and again, until the answer
is `JourneyDone` with its `result`. Any of these requests may select the
host's own `Patron` field beside the package's, and is answered both.

Another patron, signed in as `"P-2002"`, sends `journey(id: "J-77")`. The
resolver's check refuses, and the answer is the one error the host would
give for `journey(id: "no-such-id")`.

**The branch-library onboarding.** A branch's staff member starts the
onboarding of a new branch library under the scope `{"branch", "B-12"}`.
The host's access module lets the staff member belong to `B-12`, and its
`start/2` checks the scope's kind against the onboarding Path's record,
which names `"branch"`. A client that names `{"patron", "P-1001"}` for the
onboarding Path is answered the one refusal, and no Journey is started. On
the opening-hours screen a "Weekend hours" question is shown only when the
staff member has ticked "Open at weekends" on the same screen: the client
sends `journey(id: ..., draft: {open_weekends: true})` as the box is ticked,
the resolver asks `check/4` with `:present`, and the host's draft function
answers the screen presented against that draft, which the client draws in
place of the one it had.

## What this does not decide

- The GraphQL error's message and any code it carries for the one refusal,
  and the error a scope `Riddler.Journey.Scope.new/2` refuses is answered.
- The names of the configuration keys, of the two root-field objects, of the
  mutation payload type and of the object types inside `JourneyScreen`.
- Whether `reason`, `retryAfterMs` and `result` are nullable, and the
  nullability of the payload's fields beyond what Decision 6 says.
- The shape of a draft beyond the responses it carries, and the draft
  function's arguments and answers.
- What a client draws for the refusal, for a finding and for progress.
- The anonymous visitor, a subscription, an argument naming the element
  types a client supports, and host-registered element types.

---

Noted 2026-11-29. What the code on `main` at `5bc613b`, the commit tagged
`v0.1.0`, does where Decisions 4 and 7 above leave a gap. Nothing above is
changed, and this note decides nothing beyond what the operator ruled: each
paragraph says what the code does and what the operator ruled of it.

**Decision 4, the scalar's input limit.** Decision 4 says `RiddlerJSON`
carries any JSON value unchanged in either direction. As output it does. As
input, Absinthe 1.12 refuses a list at the top of an argument typed as an
open-ended scalar, as an invalid value, before the scalar's parse is asked,
so `RiddlerJSON` takes every JSON value as input except a list at the top of
the argument; a list inside an object crosses unchanged. The moduledoc of
`RiddlerGraphQL.Types.JSON` at `5bc613b` states it, and the test "a list at
the top of the argument is refused, as a literal or a variable" in
`test/riddler_graphql/types/json_test.exs` at `5bc613b` pins it. The limit
was accepted, ruled by the operator, 2026-11-29.

**Decision 7, the secret keys a draft drops.** The draft path drops from the
draft the keys of the secret questions among the elements of the screen
`present/1` answered, nested elements included
(`RiddlerGraphQL.Resolvers.journey/4` at `5bc613b`). riddler presents a
variant as the first of its candidates whose condition holds against the
root, and the root carries the stored `"responses"` (the moduledocs of
`Riddler.Screens` and `Riddler.Journey` at `v0.9.0`). So a secret question
inside a candidate that does not win under the stored responses, but would
win under the draft, is not on that screen, and a response under its key
reaches the host's draft function. This meets Decision 7's words, which drop
the key of a secret question the presented screen carries, and falls short
of its purpose, that a secret reaches the host only by a submit. The
operator carried the gap to a later round, ruled by the operator,
2026-11-29. Until it is closed, a host whose draft function must never see a
secret drops those keys from the draft itself.

---

Noted 2026-11-30. What the code on `main` at `5bc613b`, the commit tagged
`v0.1.0` and published on Hex as riddler_graphql 0.1.0, does where the words
above describe it differently. Nothing above is changed, and this note
decides nothing: each paragraph says what the code does.

**Consequences, the import lines.** The first Consequence says a host adds
two `import_types` lines. A host adds five, one for each type module the
package ships, `RiddlerGraphQL.Types.JSON`, `RiddlerGraphQL.Types.Answer`,
`RiddlerGraphQL.Types.Finding`, `RiddlerGraphQL.Types.Scope` and
`RiddlerGraphQL.Types.Journey`, before the two `import_fields` lines (the
moduledoc of `RiddlerGraphQL.Types.Journey` and the README at `5bc613b`).

**Decision 4, `JourneyScope`.** `RiddlerGraphQL.Types.Scope` at `5bc613b`
defines `JourneyScope`, but no root field and no field of a package type
answers it. Absinthe keeps it in a host's schema, where an introspection of
`__type(name: "JourneyScope")` finds it, but lists it in no
`__schema { types }` answer, and the committed schema file,
`priv/riddler_graphql.graphql` at `5bc613b`, which carries only the types
its roots reach, does not carry it. In 0.1.0 no answer a client receives
carries a `JourneyScope`; `JourneyScopeInput` is the scope a client names.

**Decision 6, `responses`.** Decision 6 writes `submitJourney`'s argument
as `responses: RiddlerJSON`. The argument is non-null, `RiddlerJSON!`
(`RiddlerGraphQL.Types.Journey` and `priv/riddler_graphql.graphql` at
`5bc613b`), so a submit without responses is refused before anything
resolves; that it is non-null was ruled by the operator, 2026-11-28.

**Decision 8, where a secret question's response crosses.** Decision 8
says a secret question's response crosses only as a mutation argument. A
client may also send one in the `journey` query's `draft` argument. The
draft path drops it before the host's draft function is called, and it
reaches that function only as the note of 2026-11-29 on Decision 7 above
says (`RiddlerGraphQL.Resolvers.journey/4` at `5bc613b`).

**Decision 8, where the host's modules are read.** Decision 8 says a
schema that imports the package's fields with no access module configured,
or no host module, does not compile. `RiddlerGraphQL.Resolvers` reads
`:host`, `:access`, `:actor_key` and `:draft` from the `:riddler_graphql`
application environment with `Application.compile_env`, so when the
package itself compiles, in the host's build. With `:host` or `:access`
unset, `RiddlerGraphQL.Config.module!/2` raises an `ArgumentError` naming
the missing key, and the host's build stops at the package, before any
schema of the host's that imports it compiles; a `:draft` that is not a
`{module, function_name}` pair stops it the same way
(`RiddlerGraphQL.Config.function!/2`; both in `lib/riddler_graphql/config.ex`
at `5bc613b`). The last Consequence, a forgotten access module is a
compile error in the host's build, holds in that form.

---

Noted 2026-12-01. The gap the note of 2026-11-29 on Decision 7 above
carried to a later round is closed, by the route ruled by the operator,
2026-11-30. Nothing above is changed.

**Decision 7, the keys a draft keeps.** The host's draft function now sees
only the responses under the keys of elements the visitor has been shown
that are not secret questions, found by presenting to a fixpoint: the keys
the screen `present/1` answered shows first, then the keys each of the
function's answers shows, the function called again while an answer that
is a screen adds a key the draft carries, and never with a key that any
screen seen carried as a secret question
(`RiddlerGraphQL.Resolvers.journey/4`). The loop ends: a key of the draft
joins the kept keys once and leaves them once at most, so the function is
called at most twice per key of the draft, plus once. It only narrows:
every call's draft is a part of what the function was given before. So a
secret question inside a variant's candidate that does not win under the
stored responses never reaches the draft function, whichever candidate
wins under the draft, and the sentence of 2026-11-29 that a host drops
those keys itself no longer describes anything a host must do. A response
under a key no screen has shown no longer reaches the function either, and
one request may call it more than once.

---

## Amendment, 2026-12-02: the sets a client supports, on every root field

Status: proposed

That the GraphQL transport takes "an optional supports: [String!] argument
on journey, startJourney, submitJourney and goBack; absent means
riddler.screens/1; no new type, no new error code" was ruled by the
operator, 2026-11-30. That `Riddler.Journey.present/3` takes the sets in its
options, that `Riddler.Journey.Host` gains an optional `present/2`, and that
"a transport calls it when the host exports it, else calls present/1 and
fits the answer itself, so 0.9.0 hosts keep working" was ruled by the
operator, 2026-11-30. The rest - what a null or empty `supports` means
here, which call fits the answer of each mutation, what the draft path
calls, and what a request without the argument answers - is this entry's
own, written 2026-12-02 at proposed.

Every cite of riddler below is of the riddler-ex repository at `dc97f4d`,
on its `main` after the commit tagged `v0.10.0` (`e3a656a`), the commit
published on Hex as riddler 0.10.0: rd-ADR-0005's Amendment of 2026-12-01
headed "named type sets, the sets a client supports, and the answer fitted
to them", its Amendment of 2026-12-01 headed "a presented screen's elements
are a tree", and `Riddler.Journey.Host`'s moduledoc, "The sets a client
supports". This repository's code is cited by its function names, from the
request that carries this entry; the record above is read at `bd36768`.

### What the record now decides

**Each of the four root fields takes `supports: [String!]`.** `journey`,
`startJourney`, `submitJourney` and `goBack` each take an optional
`supports`, a list of non-null strings, the names of the sets of element
types the client draws (`RiddlerGraphQL.Types.Journey`). No type is added
and no error code: a name the package does not know is not refused, as
riddler refuses none, and adds no type. A null `supports` and an empty
list each name no set, as riddler reads both, which is `riddler.screens/1`.

**A host module that exports `present/2` is handed the sets for every
answer.** Where the host module exports `Riddler.Journey.Host`'s optional
`present/2`, each field calls it with `%{"supports" => names}`, or `%{}`
where the client named no set, and hands its answer on as the host
answered it (`RiddlerGraphQL.Resolvers.journey/5`):

| Root field | The answer the client is handed |
|---|---|
| `journey` | what `present/2` answers, called in place of `present/1` |
| `journey` with `draft` | `present/2` is called in place of `present/1` for the screen the draft starts from; the draft function's answer is handed on as the function answered it |
| `startJourney` | after `start/2` answers, what `present/2` answers for the Journey it started |
| `submitJourney` | after `submit/2` answers a Journey, what `present/2` answers for it |
| `goBack` | after `back/2` answers a Journey, what `present/2` answers for it |

So a mutation the host takes costs one more call of `present/2`, and its
answer is where `present/2` says the Journey is after it. A mutation
answered with findings is answered as before, and `present/2` is not
called. The scope a submit and a back are checked against still comes from
`present/1`, called before the check, as Decision 8 says.

**A host module that does not export it has the answers fitted for it.**
Where the host module does not export `present/2`, each field calls
`present/1`, `start/2`, `submit/2`, `back/2` and the draft function as
before, and, where the client named a set, fits each answer it hands on
with `Riddler.Journey.fit/2` (`RiddlerGraphQL.Resolvers.journey/5`): the
read, the draft function's answer, and the answer of each mutation's
callback. A screen the sets cannot draw is answered with the refusal
riddler gives for it. That fit knows the package's own sets alone, as
riddler's Amendment of 2026-12-01 headed "named type sets" says, so a host
whose documents carry its own kinds exports `present/2`.

**A request without `supports` answers what it answered before.** Where
the client names no set and the host module does not export `present/2`,
no answer is fitted: each field answers byte for byte what
riddler_graphql 0.1.1 answered for the same Journey, with the calls 0.1.1
made. riddler already presents a screen status that names no set as
naming `riddler.screens/1` (`Riddler.Journey.present/3`), so a host's
answer that riddler presented is already fitted to it, and a document of
riddler 0.9.0's vocabulary is presented as riddler 0.9.0 presented it
(riddler's Amendment headed "named type sets", "A document of riddler
0.9.0's vocabulary"). Fitting it again would change no such answer, and
would refuse an answer a host built itself carrying a type riddler does
not know, which 0.1.0 handed a client as a screen.

**The refusal crosses as the `JourneyWaiting` it is.** riddler's refusal
for a screen the sets cannot draw is a waiting answer, `"reason"`
`"unsupported_elements"` and no `"retry_after_ms"`, and so is the one a
host's `present/2` answers, unless the host answers its own fallback
screen in its place. It crosses as `JourneyWaiting` with `reason`
`unsupported_elements` and `retryAfterMs` null, the type Decision 3 names
for every waiting answer.

**What a client named is read only as the sets.** `supports` reaches the
host module's `present/2` and riddler's `fit/2` and nothing else, and it
is not logged.

### Typespecs

The GraphQL surface is the four fields' arguments, as the committed schema
file prints them:

```graphql
journey(id: ID!, draft: RiddlerJSON, supports: [String!]): JourneyAnswer
startJourney(path: ID!, scope: JourneyScopeInput!, supports: [String!]): JourneyPayload
submitJourney(journey: ID!, screen: String!, outcome: String!,
              responses: RiddlerJSON!, supports: [String!]): JourneyPayload
goBack(journey: ID!, screen: String!, supports: [String!]): JourneyPayload
```

The options `present/2` is called with are riddler's:

```elixir
# opts: %{"supports" => [String.t()]}, or %{} where the client named none.
@callback present(journey(), opts :: map()) ::
            {:ok, Scope.t(), Journey.answer()} | {:error, :no_such_journey}
```

### Worked examples

**Patron registration, a client that draws groups.** The library's
patron app is built for `riddler.screens/2` and asks
`journey(id: "J-77", supports: ["riddler.screens/2"])`. The library's host
module exports `present/2`, which passes `"supports"` on to
`Riddler.Journey.present/3`. The resolver calls
`present/2("J-77", %{"supports" => ["riddler.screens/2"]})`, asks the
check with `:present`, and the client is handed the `patron_name` screen
with its `name_card` group kept, its question inside it. The same app's
`submitJourney(..., supports: ["riddler.screens/2"])` is answered, after
`submit/2`, with what `present/2` answers for where the Journey is then.

**The same Journey, an older client.** An app built before the argument
existed sends `journey(id: "J-77")`. The resolver calls
`present/2("J-77", %{})`, and riddler, naming no set, presents the screen
with the group replaced by a `heading` of its title and then its
question. Were the host module one that exports no `present/2`, the
resolver would call `present/1` and hand its answer on unfitted, as 0.1.1
did.

**A client that draws only the library's own kinds.** A kiosk names
`supports: ["library.kinds/1"]`. No question of `patron_name` is a kind of
that set, so riddler's answer is the refusal, and the kiosk reads
`JourneyWaiting` with `reason` `unsupported_elements` and no
`retryAfterMs`; a host whose `present/2` routes that refusal to a
fallback screen of its own hands the kiosk that screen instead.

### Why an amendment and not a note

`docs/adr/README.md` follows riddler's test: an entry is an Amendment
where the rule stated above answers a call one way, and this entry answers
the same call another. Decision 6 lists each root field's arguments, and
Decision 8's table says `journey` calls `present/1`; from this entry each
field takes `supports`, and a host module that exports `present/2` is
called through it in place of `present/1`, and once more after a
mutation's callback. "What this does not decide" above leaves "an argument
naming the element types a client supports" open; this entry decides it.

### What is unchanged

Decisions 1 to 5 and 9, and the record's notes, stand. The one refusal,
`invalid journey scope`, `draft not supported` and `draft is not an
object` are unchanged, and so is when the access check is asked: before
every host callback that starts or steps a Journey or answers a draft, and
before anything of an answer is returned, as Decision 8 says. For
`journey`, the one host call made before the check is `present/2` where
the host module exports it, in place of `present/1`, and its answer is
returned only after the check passes; after a mutation, `present/2` is
called once the check has passed and the callback has answered. The draft
function is called with the Journey and
the kept responses alone, and the keys it is handed are found as the note
of 2026-12-01 above says, from the answers before they are fitted. Decision
10's committed schema file carries the argument, an optional argument on
an existing field, which Decision 10 says is not a break. Decision 11's
floor for riddler is `~> 0.10`, the release that names the sets.

### What this does not decide

- The sets the draft function is handed: it is called with the Journey
  and the draft alone, so a host module that exports `present/2` and
  whose draft answers must be fitted fits them in that function itself.
- A field carrying the content hash riddler puts on a screen answer to a
  client that names a set; no package type has one.
- What a client draws for the refusal, and what a host's fallback screen
  holds.
- The anonymous visitor and a subscription, as above.

---

## Amendment, 2026-12-03: the draft path when the host fits nothing and the client names a set

Status: proposed

Recorded 2026-12-03, bead rgq-051. The amendment above headed "the sets a
client supports, on every root field" says two things of one path that
riddler_graphql 0.2.0 does not do, and one thing of the hash that 0.2.0
no longer leaves open. That the record says what 0.2.0 does on that path,
with no code change, was ruled by the operator, 2026-12-03. Every cite of
this repository below is read at the commit tagged `v0.2.0` (`4b327a4`),
and each answer below was run there. This entry has no code half.

The path is a `journey` read carrying a `draft`, for a host module that
does not export `present/2`, from a client whose `supports` names a set.

### What the record now decides

**The stored screen's keys are read from the fitted answer.** On that
path the field calls `present/1` and fits its answer with
`Riddler.Journey.fit/2` before the draft is read (the private `read/3`
in `RiddlerGraphQL.Resolvers`), and the keys the draft function's first
call is handed are found from that fitted screen (the private
`present_draft/6`). A screen riddler flattens for the client's sets is
therefore read as flattened: a `row`'s key, which flattening drops, is
not among the keys shown, while the keys of the questions it held are.
The keys of each answer the draft function gives are read before that
answer is fitted, as the amendment above says.

**A refused fit never calls the draft function.** Where the sets the
client names cannot draw the stored screen, the fitted answer is
riddler's refusal. That includes a stored screen holding a host's kind,
whatever sets the client names, that host's set among them, since
`Riddler.Journey.fit/2` knows the package's own sets alone. The refusal
is a waiting answer with `"reason"` `"unsupported_elements"`. A waiting
answer has no screen to present again, so the field answers it, as
`JourneyWaiting` with `reason` `unsupported_elements`, and the draft
function is not called.

**`JourneyScreen` carries the hash.** riddler_graphql 0.2.0's
`JourneyScreen` has a nullable field `hash`, read from the answer's
`"hash"` (`RiddlerGraphQL.Types.Answer`), and the committed schema file
prints it. It is null where the answer carries none, as it does for a
client that names no set.

### Which sentences this supersedes

- "the keys it is handed are found as the note of 2026-12-01 above says,
  from the answers before they are fitted", under "What is unchanged" in
  the amendment above: on the path above, the stored screen's keys are
  read after `present/1`'s answer is fitted.
- "each field calls `present/1`, `start/2`, `submit/2`, `back/2` and the
  draft function as before", in the same amendment's paragraph on a host
  module that does not export `present/2`: on the path above, a refused
  fit answers the refusal and the draft function is not called.
- "A field carrying the content hash riddler puts on a screen answer to a
  client that names a set; no package type has one", under "What this
  does not decide" in the same amendment: this entry drops it, since
  `JourneyScreen.hash` decides it.

### Why an amendment and not a note

`docs/adr/README.md` follows riddler's test: an entry is an Amendment
where the rule stated above answers a call one way, and this entry
answers the same call another. The amendment above answers which keys the
draft function is handed, and whether it is called, one way on the path
above; this entry answers both another way.

### What is unchanged

Nothing under `lib/` changes, and every answer riddler_graphql 0.2.0
gives stands. A request without `supports`, and a host module that
exports `present/2`, take the draft path as the amendment above says, and
a request without `supports` still answers what riddler_graphql 0.1.1
answered. The draft function is still never handed a key no screen has
shown, nor a key a screen seen carried as a secret question.
