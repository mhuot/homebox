# This fork

`mhuot/homebox` is Homebox as released upstream, plus one change: **Archive / Unarchive** for one or several rows in the item table's actions menu. It runs at home; the change is also on the `archive-selected` branch, based on upstream `main`, should it go upstream as a pull request.

| Branch | Holds |
| --- | --- |
| `release` (default) | An upstream **release** plus this fork's commits. This is what is built and deployed |
| `main` | A plain copy of upstream `main`, untouched |
| `archive-selected` | The change on upstream `main`, for a possible pull request |

`release` is never merged with upstream `main`: that carries database migrations no release has shipped. Do not use GitHub's "Sync fork" button on `release`; `check-base.sh` makes the build refuse if someone does.

| File | Does |
| --- | --- |
| `.github/workflows/fork-sync.yml` | Daily: merges the newest upstream release into `release` once it is a week old, then starts the build |
| `.github/workflows/fork-build.yml` | Tests, builds and publishes `ghcr.io/mhuot/homebox-mhuot:<release>-archive` and `:deploy` |
| `fork/sync-release.sh` | The merge. Settles conflicts in generated files by regenerating; stops on any other conflict |
| `fork/check-base.sh` | Prints the release `release` is built on; fails if it holds unreleased upstream commits |
| `fork/regenerate.sh` | Regenerates the API docs and TypeScript types (upstream's `task swag` and `task typescript-types`) |
| `fork/ui-test.mjs` | Browser test of the archive menu against a built image |

Upstream's own workflows are disabled on this fork. Images are built for linux/amd64 only.
