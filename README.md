# Ad Astra

An Apple TV app for tvOS.

## Branches

- `main` is the only long-lived branch. Work goes on a `feat/…` or `fix/…` branch cut from `main` and comes back by pull
  request, squash-merged.
- A release can be cut from `main` at any time.
- The `Protect main` ruleset requires the `guard-docs / check-forbidden-docs` check, signed commits, and a linear
  history.

## Local setup

Needs Xcode (the version in `.xcode-version`), Homebrew bash 4.4 or later, and Node for one Markdown linter. macOS ships
bash 3.2, so on a Mac with only Xcode, run `brew install bash node` first. `scripts/tools.sh install` then downloads
the other checking tools at the versions and checksums it pins, into `~/Library/Caches/ad-astra-tv/`. They are for Apple
silicon, and no `brew upgrade` changes them.

```bash
brew install bash node
scripts/tools.sh install
git config core.hooksPath scripts/hooks
```

The pre-commit hook runs the `lint` checks on what is staged. The pre-push hook runs the `lint` and `core` checks, and
`build` when a pushed commit changes what the app or its tests are built from; the
`app` tests are not part of a push, and `scripts/check.sh app` runs them once before a merge. A changed pin names a new
tools folder, so run `scripts/tools.sh install` again after you pull one.

The `app` tests need a tvOS simulator runtime (Xcode, Settings, Components) with an Apple TV 4K (4th generation) device.
To use another simulator, export `DESTINATION` first; see [Checks](#checks).

## Build and test

Requires Xcode 26 or later with a tvOS 26 or later simulator runtime installed.

Run the package tests on the Mac:

```bash
swift test --package-path Packages/AdAstraCore
```

Build and run the app and UI tests in the tvOS simulator. Pick an Apple TV from `xcrun simctl list devices available`
and pass its identifier:

```bash
xcodebuild test -project AdAstraTV.xcodeproj -scheme AdAstraTV \
  -destination 'platform=tvOS Simulator,id=<simulator-id>' -derivedDataPath .build/dd CATALOG_URL=
```

A passing run ends with `** TEST SUCCEEDED **`. Warning and error-looking lines earlier in the output come from the
build tools and the simulator, and do not change the result.

`Config/Shared.xcconfig` holds the build settings. To change `APP_BUNDLE_ID` or `CATALOG_URL`, add `NAME=value` to the
`xcodebuild` command.

| Setting         | Default                                             | Meaning                                                      |
| --------------- | --------------------------------------------------- | ------------------------------------------------------------ |
| `APP_BUNDLE_ID` | `com.example.adastratv`                             | Bundle identifier. The app extension appends a suffix to it. |
| `CATALOG_URL`   | `https://adastratv-data.davies.fyi/v1/catalog.json` | Address of the data files. Empty uses the bundled samples.   |

The app reads the hosted files by default. `CATALOG_URL=` (an empty value) makes a build use the bundled samples, and a
build against the development server sets `CATALOG_URL` to that server's address, which `Tools/devserver/devserver.py`
prints when it starts.

`xcodebuild test` without the development server needs `CATALOG_URL=`, as the command above has it, or the app and the
tests read the public files. A UI test that sends commands to the development server skips unless `CATALOG_URL` is a
plain `http` address.

A Debug build shows its build number on the app icon, centered in front of the picture, and sets `CFBundleVersion` to
the count of commits in the built commit's history. The icon adds a `+` when the tree has uncommitted changes or
untracked files. The run script phase "Number the build" runs `scripts/number-icon.swift` after the resources are
copied, and changes only the built product, never the files in `App/Assets.xcassets`. Release builds keep the plain icon
and the `CURRENT_PROJECT_VERSION` in `Config/Shared.xcconfig`. Without git history, Debug uses that same version and
prints a note; in a shallow clone it counts only the commits fetched and prints a warning. The phase needs the git
history and writes into the product, so the script sandbox stays off for these targets.

The repository sets no signing team. For a device build, pass your own team and your own `APP_BUNDLE_ID` on the
`xcodebuild` command line. Xcode's Signing & Capabilities tab shows the name of the team setting.

## Checks

`scripts/check.sh [lint|core|build|app]` runs one stage, or `lint`, `core` and `app` one after another with no
argument. The hooks call it and name no tool themselves.

| Stage   | Runs                                                                                                         |
| ------- | ------------------------------------------------------------------------------------------------------------ |
| `lint`  | SwiftFormat, SwiftLint, shellcheck, shfmt, actionlint, markdownlint, plist and JSON validity, core-env guard |
| `core`  | The Xcode version matches `.xcode-version`, then the package tests and the development server's own tests    |
| `build` | `xcodebuild build-for-testing` of the app and its tests for any tvOS simulator, which starts none            |
| `app`   | The development server, then `xcodebuild test` on the simulator named by `DESTINATION`, against that server  |

`DESTINATION` defaults to `platform=tvOS Simulator,name=Apple TV 4K (4th generation)`. Set it to the simulator you
use, for example `DESTINATION='platform=tvOS Simulator,id=<simulator-id>' scripts/check.sh app`.

The `app` stage starts `Tools/devserver/devserver.py` on port `DEVSERVER_PORT` (8791 by default), passes the app its
`CATALOG_URL` and the tests their `TEST_RUNNER_DEVSERVER`, and stops the server when the stage ends, whether it passes,
fails, or is interrupted. It fails when the port is already in use, so a second run on the same Mac sets another one:
`DEVSERVER_PORT=8792 scripts/check.sh app`. `DESTINATION_2`, `DESTINATION_3` and on name further simulators, each a
different one and with no gap in the numbers: the stage builds once and shares the test classes among them by measured
time, each side against its own server on the next port after `DEVSERVER_PORT` (8792, 8793 and on by default), which
must be free too. The times come from the last run that passed in the same checkout, or from
`scripts/app-test-times.txt`. The stage fails when a test of the build did not run exactly once. It also fails when any
test is skipped, because tests that need the server skip without its address and `xcodebuild` still reports success. The
output gives the counts of passed, failed, and skipped tests, then names the failed and skipped ones. A test that runs
past 120 s fails, and one that asks for a longer allowance gets at most 180 s, so a test that never ends cannot hold the
stage.

- Commit: `lint` on the staged content.
- Push: `lint` and `core` together, and `build` beside them when a pushed commit changes a Swift file under `App/`,
  `TopShelf/` or `Packages/`, or anything under `AppTests/`, `UITests/`, `AdAstraTV.xcodeproj/` or `Config/`. A line
  then says the `app` tests are not part of a push. The hook stops first if the working tree has changes or untracked
  files, or if the push sends a commit other than the checked-out one, because the checks read the checked-out files.
- Merge: `scripts/check.sh app`, run once before a merge.

Only the Xcode in `.xcode-version` and the simulator `DESTINATION` names are tested. Xcode 26 and tvOS 26 are not.

`scripts/tools.sh run swiftformat .` applies the Swift format; the hooks only check.

Times on an Apple silicon Mac with warm build folders: a commit takes about 2 s, a push about 14 s (`build` runs
beside the other checks and takes about 6 s, or 45 s with its build folder empty), and `scripts/check.sh app` about 45 to
50 minutes on one simulator and about 10 on four simulators (the UI tests take almost all of it). A first push with
empty build folders takes longer.

## Releases

There is no release process yet. The app is meant to ship through TestFlight and the App Store.

## License

This project is source available under the [PolyForm Strict License 1.0.0](LICENSE). You may use it for noncommercial
purposes. You may not use it commercially, distribute it, change it, or make new works based on it.
