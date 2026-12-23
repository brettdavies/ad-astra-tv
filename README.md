# Ad Astra TV

An Apple TV app for tvOS.

## Branches

- `main` is the only long-lived branch. Work goes on a `feat/…` or `fix/…` branch cut from `main` and comes back by pull
  request, squash-merged.
- A release can be cut from `main` at any time.
- The `Protect main` ruleset requires the `guard-docs / check-forbidden-docs` check, signed commits, and a linear
  history.

## Local setup

The hooks in `scripts/hooks/` run on commit once git points at them:

```bash
git config core.hooksPath scripts/hooks
```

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
  -destination 'platform=tvOS Simulator,id=<simulator-id>' -derivedDataPath .build/dd
```

A passing run ends with `** TEST SUCCEEDED **`. Warning and error-looking lines earlier in the output come from the
build tools and the simulator, and do not change the result.

`Config/Shared.xcconfig` holds the build settings. To change `APP_BUNDLE_ID` or `CATALOG_URL`, add `NAME=value` to the
`xcodebuild` command.

| Setting         | Default                 | Meaning                                                      |
| --------------- | ----------------------- | ------------------------------------------------------------ |
| `APP_BUNDLE_ID` | `com.example.adastratv` | Bundle identifier. The app extension appends a suffix to it. |
| `CATALOG_URL`   | empty                   | Address of the data files. Empty uses the bundled samples.   |

The repository sets no signing team. For a device build, pass your own team and your own `APP_BUNDLE_ID` on the
`xcodebuild` command line. Xcode's Signing & Capabilities tab shows the name of the team setting.

## Releases

There is no release process yet. The app is meant to ship through TestFlight and the App Store.

## License

This project is source available under the [PolyForm Strict License 1.0.0](LICENSE). You may use it for noncommercial
purposes. You may not use it commercially, distribute it, change it, or make new works based on it.
