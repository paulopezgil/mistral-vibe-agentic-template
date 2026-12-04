#!/usr/bin/env bash
# Create the working branch for an issue, in the current checkout.
# Usage: start-branch.sh <feat|fix|hotfix> <issue> <slug>

set -euo pipefail

usage() {
    cat <<EOF
Usage: start-branch.sh <feat|fix|hotfix> <issue> <slug>

Creates <type>/<issue>-<slug> from origin/dev (feat, fix) or origin/main (hotfix)
and switches to it. Untracked files (such as the plan in docs/plans/) come along.

  <type>   feat | fix | hotfix
  <issue>  GitHub issue number
  <slug>   kebab-case, at most 5 words, e.g. add-refresh-tokens

Refuses if tracked files have uncommitted changes or the branch already exists.

Example:
  .vibe/skills/git/scripts/start-branch.sh feat 123 add-refresh-tokens
EOF
}

if [[ $# -ne 3 ]]; then
    usage >&2
    exit 1
fi

type="$1" issue="$2" slug="$3"

case "$type" in
    feat|fix) base="origin/dev" ;;
    hotfix)   base="origin/main" ;;
    *) echo "Error: type must be feat, fix or hotfix, got: $type" >&2; exit 1 ;;
esac

if ! [[ "$issue" =~ ^[0-9]+$ ]]; then
    echo "Error: <issue> must be a number, got: $issue" >&2
    exit 1
fi

if ! [[ "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+){0,4}$ ]]; then
    echo "Error: <slug> must be kebab-case, at most 5 words, got: $slug" >&2
    exit 1
fi

branch="${type}/${issue}-${slug}"

if ! git diff --quiet || ! git diff --cached --quiet; then
    echo "Error: tracked files have uncommitted changes; commit or stash them first" >&2
    exit 1
fi

if git show-ref --quiet --verify "refs/heads/$branch"; then
    echo "Error: branch $branch already exists locally (git switch $branch to continue it)" >&2
    exit 1
fi

git fetch --quiet origin

if git show-ref --quiet --verify "refs/remotes/origin/$branch"; then
    echo "Error: branch $branch already exists on origin" >&2
    exit 1
fi

git switch --quiet --no-track -c "$branch" "$base"

echo "On branch $branch (from $base)."
echo "When done: .vibe/skills/git/scripts/open-feature-pr.sh --title \"${type/hotfix/fix}(<scope>): <subject> (#$issue)\""
