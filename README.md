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

## Releases

There is no release process yet. The app is meant to ship through TestFlight and the App Store.

## License

This project is source available under the [PolyForm Strict License 1.0.0](LICENSE). You may use it for noncommercial
purposes. You may not use it commercially, distribute it, change it, or make new works based on it.
