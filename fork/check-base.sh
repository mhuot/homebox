#!/usr/bin/env bash
# Print the upstream release this branch is built on (for example v0.27.1).
#
# Fails if the branch holds upstream commits newer than that release, which
# happens after a click on GitHub's "Sync fork" on it (that merges upstream main).
# Upstream main carries database migrations that no release has shipped, and
# an image built from it would migrate the live database past every release.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

upstream_url=${UPSTREAM_URL:-https://github.com/sysadminsmedia/homebox.git}
git remote get-url upstream >/dev/null 2>&1 || git remote add upstream "$upstream_url"
git fetch -q upstream main --tags --force

base=""
for t in $(git tag -l 'v*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -rV); do
  if git merge-base --is-ancestor "$t" HEAD; then base=$t; break; fi
done
if [ -z "$base" ]; then
  echo "No upstream release in this branch's history." >&2
  exit 1
fi

extra=$(comm -12 <(git rev-list "$base..HEAD" | sort) <(git rev-list "$base..upstream/main" | sort) | wc -l)
if [ "$extra" -gt 0 ]; then
  echo "This branch has $extra upstream commit(s) newer than $base (from upstream main, not a release). Refusing." >&2
  exit 1
fi
echo "$base"
