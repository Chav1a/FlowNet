# Swift and project conventions

These conventions apply to all first-party code in this repository, whether it was inherited from
NuvioTVOS or written for FlowNet, and to the future FlowNet Mobile repository. They describe how
equivalent problems are solved here, so a developer moving between components finds the same
approaches. They come from idiomatic Swift, Apple's platform guidance and the best existing code
in this project, for example `StreamsRepository` (request and session ownership), the built-in
Usenet component (profile-bound work, injected storage) and `ProfileSettings` (per-profile stores).

The [engineering standards](../../CONTRIBUTING.md#engineering-standards),
[tvOS UI rules](tvos-ui-rules.md) and [maintenance notes](maintenance-notes.md) still apply.
Where an existing file differs from these conventions, change it only as part of work that has
its own justification (a review, a fix, a feature). Don't reformat or rename code just to match.

## Files and naming

- Name a file after its primary type. Put an extension that adds one concern to a type in
  `Type+Concern.swift` when it is large enough to stand alone; keep small extensions beside the
  type.
- Types and protocols are `UpperCamelCase`; everything else is `lowerCamelCase`. New names write
  acronyms as Foundation does: `profileID`, `baseURL`, `apiKey`. Existing names that match a wire
  format or a stored key (`videoId`, `addonId`) keep their spelling; don't rename them for style.
- Name things for what they mean to the caller, not how they are built: `activeProfileScope`,
  not `scopeString`. Booleans read as assertions: `isLoading`, `hasEpisodeNumbers`, `canRetry`,
  `shouldAutoplay`.
- Functions with side effects are verbs (`save`, `refresh`, `cancelSearch`); functions that return
  a value without side effects are nouns or `make…` (`requestKey(…)`, `makeClient()`).
- Use one word for one concept across components. In particular, an indexer's or server's
  **priority** (the user-assigned rank, 1 is highest) is not its **position** (its index in a
  list). Name and document them separately.

## Formatting

- Four spaces per indentation level, no tabs.
- Aim for lines of at most 120 characters; a line over 140 characters needs a reason (a long
  string literal or URL). Break long calls one argument per line, with the closing parenthesis on
  its own line, as Xcode formats them.
- One blank line between declarations, none at the start or end of a scope, never two in a row.
- Group a type's members with `// MARK: - Section` when the type is long enough to need sections.
- Don't put a statement and a nested statement on one line (`if a { x } else { y }` spanning
  several statements). A single short `guard … else { return }` on one line is fine.

## Control flow and optionals

- Use `guard` for preconditions and early exits, so the main path stays at the left margin. Use
  `if` when both branches are normal outcomes.
- Unwrap with `if let value` / `guard let value` (the shorthand form when the name stays the same).
  Never test for `nil` and then force-unwrap (`x != nil && x!.y`); bind it, or use `map`, `??` or
  optional chaining.
- Force unwrapping (`!`, `try!`, `as!`) is allowed only for programmer invariants that can't fail
  at runtime: a literal URL, a constant regular expression, a resource bundled with the app. Say
  why in a comment when it isn't obvious.
- Prefer `switch` over chains of `if … else if` on the same value, and make switches over the
  app's own enums exhaustive (no `default`), so a new case is a compile error where it matters.
- Keep nesting shallow: extract a named helper when a block needs a comment to say what it does,
  or when nesting goes deeper than about three levels.

## Errors and failure handling

- A failure the caller can act on is thrown (or returned as a typed result) with a domain error
  (`BuiltInUsenetError`, `StremioAddonError`, …), not converted to `nil` or an empty value.
- `try?` is for failures where the fallback is genuinely correct (a missing optional cache, a
  best-effort cleanup). If that isn't obvious, a short comment says why.
- Never silently drop a failure that loses or corrupts data, credentials or account state:
  report it, keep the original data and leave a way to retry (see the maintenance notes'
  persistence invariants).
- Fail securely: on any doubt about a credential, a profile or an account boundary, refuse the
  operation rather than continue with another profile's data.
- Never log, print or put into an error message a credential, token, API key, cookie or a URL
  that contains one.

## Concurrency

- State that the interface reads lives on the main actor (`@MainActor` types). Shared mutable
  state used off the main actor lives in an `actor`. A lock (`NSLock`) is for small synchronous
  caches that must be readable from any context; hold it only around the state it protects, never
  across an `await` or a callback.
- **Bind async work to its profile.** Capture the profile scope or `UserDefaults` store when the
  work starts and pass it through the whole operation. Never read `ProfileSettings.current` or
  `activeProfileScope` again after an `await`, a timer or a callback.
- Whoever starts a `Task` owns it: keep the handle when the work may need cancelling or replacing,
  cancel it when its owner goes away or starts a newer run, and check `Task.isCancelled` (or use a
  run counter or request key) before applying a result, so stale work never overwrites newer state.
- Use structured concurrency (`async let`, task groups) for parallel work with one owner.
  `Task.detached` only when the work must deliberately leave the current actor and its priority.
- In async code, hop to the main actor with `await MainActor.run` or `@MainActor` functions, not
  `DispatchQueue.main`. Callback-based APIs keep their documented queue.
- `@unchecked Sendable` and `nonisolated(unsafe)` need a comment saying what makes the access safe
  (the lock, the queue, or "set only during tests").

## Dependencies, state and ownership

- Each piece of state has one owner that changes it; others read it or ask the owner to change it.
  Views don't write to stores directly when a view model or service owns that state.
- Expose state read-only (`private(set)`, `@Published private(set)`) and change it through methods
  that keep its invariants.
- Existing app-wide services are reached through `shared`. New code takes its collaborators as
  initializer parameters with the shared instance as the default, so tests can substitute them.
  Add a new singleton only for something that is genuinely one per process.
- Persisted settings go through `ProfileSettings` stores and `SettingsKey` (or the component's
  documented key), never ad-hoc `UserDefaults.standard` keys. Persistence keys, Keychain service
  names and stored formats are a compatibility contract: change them only with a migration.
- Credentials live in the Keychain through the component's credential store, never in
  `UserDefaults` or in synced payloads.
- Communicate between components with direct calls or an owned publisher. A notification is for
  broadcasts with several independent listeners; its name and `userInfo` keys are constants.

## Access control and structure

- Default to `private`. Use `private(set)` for state others may read. Leave a member `internal`
  only when another type or a test (`@testable import`) uses it. The app target has no `public`
  API. Use `fileprivate` only for a same-file helper type that needs it.
- A function does one thing at one level of abstraction. When a function grows past roughly
  60 lines or mixes orchestration with details, extract the details into named functions.
- A type has one responsibility. When a file holds several unrelated types or concerns, move the
  cohesive ones to their own files, but only when the new boundary is genuinely clearer; don't
  split files mechanically.
- Don't add protocols, wrappers, factories or layers for a single implementation. A protocol
  earns its place with a second implementation or a test double that can't be injected otherwise.

## SwiftUI on tvOS

- Follow the [tvOS UI rules](tvos-ui-rules.md): native `Button` with `PosterCardButtonStyle` for
  cards, focus through `@FocusState` and `.focused`, the overlay and focus-restoration rules.
- `body` describes the view and does no work: no sorting, decoding, formatting of large data or
  I/O. Compute in the view model or in cached state, off the main actor when it's heavy.
- A view owns transient presentation state (`@State`, `@FocusState`); data and its loading belong
  to a view model (`@StateObject` where the view creates it, `@ObservedObject` where it's passed in)
  or a service.
- Keep identities stable: explicit `id`s from the model, never indices or freshly generated UUIDs
  for data that persists across updates.
- Extract a subview as a `struct` when it has its own state, inputs or focus behavior; a private
  computed property or `@ViewBuilder` function is fine for a static fragment of one view.
- Screens with several panes (Settings) choose the pane with one `switch` over an enum, not with a
  repeated `if pane == …` in each section.
- User-facing text comes from `L10n.string(_:fallback:)`. Keys are looked up by exact name, so a
  key built at runtime must keep every variant it can produce.

## Comments and documentation

- Comment why, not what: the reason for a non-obvious decision, an invariant, a platform quirk, a
  compatibility constraint. Delete comments the code already says, and fix comments the code no
  longer matches.
- Document non-obvious declarations with `///`. Refer to parameters and symbols in backticks.
- Changes to inherited files are recorded in [NOTICE.md](../../NOTICE.md) (GPL-3.0 section 5(a)).
  A change that adds a FlowNet hook or changes inherited behavior is also marked at the change
  with a `Fork (FlowNet TV):` comment that explains it. Readability changes that don't change
  behavior aren't marked inline; the NOTICE entry and the commit record them.
- Comments and documentation describe the code as it is. History belongs in commit messages, the
  NOTICE record and dated sections of the maintenance notes.

## Tests

- Unit tests use XCTest. A test class is named after what it covers (`StreamRankingTests`), and
  a test method says the behavior it checks as a sentence (`testASearchWithNothingToLookForFinishesWithoutARequest`).
- Arrange, act, assert, in that order. Assert the observable result (returned values, stored
  state, requests sent, notifications posted), not private implementation details.
- Each test owns its fixtures: a unique profile scope or `UserDefaults(suiteName:)` per test, and
  any global seam it swaps (`BuiltInUsenetStore.storage`, `URLProtocol` stubs) restored in
  `tearDown`. Credentials go through `TestProviderCredentials`, as the app stores them.
- Tests are deterministic: no real network, no wall-clock sleeps for synchronization (use
  expectations, injected clocks or awaited results), no dependence on test order.
- Assertions in loops carry a message that identifies the case.
- A test is never weakened, skipped or exempted to make CI pass. A skip states its reason in the
  `XCTSkip` message.

## Scripts, workflows and build configuration

- The Xcode project is generated from `tvosApp/Project.swift`; build settings layer through the
  xcconfig files in `tvosApp/Configurations/` and `.github/fork/Fork.xcconfig`.
- Shell scripts start with `set -euo pipefail` and quote every expansion. PowerShell scripts set
  `$ErrorActionPreference = 'Stop'`. Python scripts use the standard library only, run with
  Python 3, and exit non-zero on failure.
- CI steps fail loudly: a check that can't run is a failure, not a skip. Secrets come only from the
  workflow's secrets and never reach logs.
- A script states at the top what it does, what it reads and writes, and how to run it.
