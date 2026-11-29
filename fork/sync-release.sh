#!/usr/bin/env bash
# Merge the newest upstream Homebox release into the current branch (the fork's release branch).
#
#   fork/sync-release.sh                 newest release, once it is SOAK_DAYS old
#   fork/sync-release.sh --tag v0.28.0   that release, now
#
# Prints result=<merged|uptodate|waiting|conflict> and tag=<tag> (also to
# $GITHUB_OUTPUT when set). Exits 0, except 2 for a conflict that needs a person:
# the merge is aborted and nothing is committed.
#
# Conflicts only in generated files (API docs, TypeScript types) are settled by
# taking upstream's copy and regenerating; that is also done after every merge,
# so the generated files always match the merged code. Commits say [skip ci];
# the caller starts the build itself. Needs go, node and pnpm for regenerating.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

SOAK_DAYS=${SOAK_DAYS:-7}
UPSTREAM_REPO=${UPSTREAM_REPO:-sysadminsmedia/homebox}
upstream_url=${UPSTREAM_URL:-https://github.com/$UPSTREAM_REPO.git}
GENERATED='^(backend/app/api/static/docs/|docs/public/api/|frontend/lib/api/types/)'
tag=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tag) tag=$2; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 64 ;;
  esac
done

out() {
  echo "$1"
  if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "$1" >> "$GITHUB_OUTPUT"; fi
}

git remote get-url upstream >/dev/null 2>&1 || git remote add upstream "$upstream_url"
git fetch -q upstream main --tags --force

if [ -z "$tag" ]; then
  release=$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} \
    "https://api.github.com/repos/$UPSTREAM_REPO/releases/latest")
  read -r tag age_days < <(python3 -c '
import json, sys, datetime as dt
r = json.load(sys.stdin)
age = dt.datetime.now(dt.timezone.utc) - dt.datetime.fromisoformat(r["published_at"].replace("Z", "+00:00"))
print(r["tag_name"], age.days)' <<<"$release")
  if git merge-base --is-ancestor "$tag" HEAD 2>/dev/null; then
    out "result=uptodate"; out "tag=$tag"; exit 0
  fi
  if [ "$age_days" -lt "$SOAK_DAYS" ]; then
    echo "$tag is $age_days day(s) old; waiting until it is $SOAK_DAYS."
    out "result=waiting"; out "tag=$tag"; exit 0
  fi
fi

if ! [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "$tag is not a stable release tag." >&2; exit 64
fi
if ! git merge-base --is-ancestor "$tag" upstream/main; then
  echo "$tag is not on upstream main; not merging it." >&2; exit 64
fi
if git merge-base --is-ancestor "$tag" HEAD; then
  out "result=uptodate"; out "tag=$tag"; exit 0
fi

if ! git merge --no-ff --no-edit -m "Merge upstream release $tag [skip ci]" "$tag"; then
  conflicts=$(git diff --name-only --diff-filter=U)
  other=$(grep -v -E "$GENERATED" <<<"$conflicts" || true)
  if [ -n "$other" ]; then
    git merge --abort
    echo "Conflicts outside the generated files:" >&2
    echo "$other" >&2
    out "result=conflict"; out "tag=$tag"
    exit 2
  fi
  echo "Conflicts only in generated files; taking upstream's copy and regenerating."
  # shellcheck disable=SC2086
  git checkout --theirs -- $conflicts
  # shellcheck disable=SC2086
  git add -- $conflicts
  git commit -q --no-edit
fi

fork/regenerate.sh
git add -A -- backend/app/api/static/docs docs/public/api frontend/lib/api/types
if ! git diff --cached --quiet; then
  git commit -q -m "Regenerate API docs and types after merging $tag [skip ci]"
fi

out "result=merged"; out "tag=$tag"
