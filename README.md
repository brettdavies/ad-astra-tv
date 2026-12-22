# appletv-app

An Apple TV app for tvOS. `appletv-app` is a working name until the app is branded.

## Branches

- `dev` is the integration branch. Work goes on a `feat/…` or `fix/…` branch cut from `dev` and comes back by pull
  request, squash-merged.
- `main` receives releases only, through a `release/…` branch and a pull request. The `Protect main` ruleset requires
  the guard checks in `.github/workflows/`, signed commits, and a linear history.

## Local setup

The hooks in `scripts/hooks/` run on commit once git points at them:

```bash
git config core.hooksPath scripts/hooks
```

## Releases

There is no release process yet. The app is meant to ship through TestFlight and the App Store.

## License

Apache-2.0; see [LICENSE](LICENSE).
