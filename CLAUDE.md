# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

FitApp is a personal iOS strength-training and calorie-tracking app (SwiftUI, SwiftData), installed on the owner's iPhone. The UI, code comments, test names and commit messages are in French. Explain iOS-specific choices in a sentence or two.

## Commands

```sh
# Business rules only: fast, no simulator
swift test --package-path FitCore
swift test --package-path FitCore --filter NutritionTests

# Build the app
xcodebuild build -project FitApp.xcodeproj -scheme FitApp -destination 'platform=iOS Simulator,name=iPhone 17'

# All app unit and UI tests (slow)
xcodebuild test -project FitApp.xcodeproj -scheme FitApp -destination 'platform=iOS Simulator,name=iPhone 17'

# One suite, or one test (Swift Testing needs the trailing parentheses and the quotes)
xcodebuild test ... -only-testing:FitAppTests/StoreTests
xcodebuild test ... -only-testing:'FitAppTests/StoreTests/seanceVideNonEnregistree()'
# UI tests are XCTest: no parentheses
xcodebuild test ... -only-testing:FitAppUITests/SessionFlowTests/testSeanceCompleteAbandonEtSuppression

# Performance benchmark, off by default (simulated 5-year history)
TEST_RUNNER_FITAPP_BENCH=1 xcodebuild test ... -only-testing:FitAppTests/BenchmarkTests
```

No linter or formatter is configured. The Xcode project uses synchronized folders: a new file under `FitApp/`, `Shared/`, `FitWidgets/` or a test folder joins its target without editing `project.pbxproj`.

## Architecture

- `FitCore/`: local Swift package with the pure business rules (progression, deload, rest timer, stats, coaching facts, nutrition, seed program and foods). It imports only Foundation. Every computed number (load, volume, record, calorie target) belongs here, with tests.
- `FitApp/Data/`: SwiftData models and the operations on them. `Store` (an enum with static functions, extended across several files) is the entry point for reading and changing the database; it calls FitCore.
- `FitApp/Services/`: system integrations (HealthKit, Bluetooth heart rate, system music player, on-device Foundation Models coach).
- `FitApp/Views/`: SwiftUI screens. `RootView` holds the tabs and presents the open session (a `WorkoutSession` with `endedAt == nil`), so a session survives an app restart.
- `Shared/`: compiled into both the app and the widget: rest timer controller, Live Activity attributes and intents, `Theme`. `LiveActivityIntent`s run in the app process. `FitWidgets/` is only the Live Activity UI.
- `FitApp/Library/`: the bundled free-exercise-db catalog (`catalog.json` and images, read-only) and `french.json`, French instructions keyed by program exercise key. Keys starting with `lib-` point straight to a catalog entry.

### Changing the data model

A reinstall must keep the data already on the phone. A model change means all of:

1. A new `SchemaVN.swift`; earlier schemas stay frozen.
2. In `Models.swift`, move the typealiases to the new schema and add it, with its stage, to `MigrationPlan`.
3. Point `Store.makeContainer` at it.
4. Carry the new fields through `Backup` (bump `currentVersion`, keep new keys optional so older files still decode, and bound them in `validate()`).
5. Cover the migration and the backup round trip in `FitAppTests`.

### Conventions that span files

- Save with `context.saveReporting()` so failures reach the user; full-screen presentations need their own `.saveErrorAlert()`.
- The coach model classifies, picks and writes text. It never computes loads or volumes, its exercise suggestions come from the bundled catalog, and the screens keep working when the model is unavailable.
- The `-uitest` launch argument (debug builds) gives an in-memory, freshly seeded database and clears some preferences. A new persisted preference may need adding to that reset in `FitAppApp`, and to `Preferences` in `Safety.swift` if backups should carry it.

## Constraints

- iOS 26 deployment target, Swift 6. No server, account or API key; everything works offline and no data leaves the device.
- No third-party dependency without asking.
- Free Apple account (Personal Team): no paid capabilities, no MusicKit, provisioning profile expires after 7 days. HealthKit does sign with it. Keep the bundle ID `com.nilexx.fitapp` and the team, or a reinstall loses the app's data.
- Dark theme (colors in `Shared/Theme.swift`), touch targets of at least 44 pt, usable one-handed in the gym.

## Project documents

`AMELIORATIONS-ROADMAP.md` describes the planned versions; `AVANCEMENT.md` tracks what is delivered and what still has to be checked on the iPhone (update it when delivering). `prompt-claude-code.md` is the original brief, including the preloaded PPL program and progression rules; the app has since grown past it (for example the current tabs).
