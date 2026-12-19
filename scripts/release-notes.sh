#!/bin/bash
# Writes the notes for a GitHub release to standard output, using .github/release-notes.md:
# the version and date, a link to the full changelog, and the commits since the previous v* tag,
# grouped by their Conventional Commits type (feat: → Features, fix: → Fixes, ...).
# usage: bash scripts/release-notes.sh v1.0.0
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TAG="${1:?usage: $0 TAG}"
cd "$ROOT"

REPOSITORY="${GITHUB_REPOSITORY:-$(git remote get-url origin | sed -E 's#^.*github\.com[:/]##; s#\.git$##')}"
VERSION="${TAG#v}"
DATE="$(git for-each-ref --format='%(creatordate:short)' "refs/tags/$TAG")"
if [ -z "$DATE" ]; then
  echo "there is no tag $TAG" >&2
  exit 1
fi

if PREVIOUS="$(git describe --tags --abbrev=0 --match 'v*' "$TAG^" 2>/dev/null)"; then
  RANGE="$PREVIOUS..$TAG"
  CHANGELOG_URL="https://github.com/$REPOSITORY/compare/$PREVIOUS...$TAG"
else
  RANGE="$TAG"
  CHANGELOG_URL="https://github.com/$REPOSITORY/commits/$TAG"
fi

# Oldest first. Each line: short hash, a tab, the subject.
COMMITS="$(git log --reverse --no-merges --format='%h%x09%s' "$RANGE")"

# One section per type, in this order; subjects of any other form go under Other.
SECTIONS="feat:Features fix:Fixes perf:Performance refactor:Refactoring docs:Documentation test:Tests build:Build ci:CI chore:Chores revert:Reverts"
TYPE_PATTERN='^([a-z]+)(\([^)]*\))?!?: (.*)$'

section() { # $1 = type ("" for Other), $2 = title
  local lines="" hash subject
  while IFS=$'\t' read -r hash subject; do
    [ -n "$hash" ] || continue
    if [[ "$subject" =~ $TYPE_PATTERN ]]; then
      local type="${BASH_REMATCH[1]}" text="${BASH_REMATCH[3]}"
      if [ -n "$1" ] && [ "$type" = "$1" ]; then
        lines+="- $text ($hash)"$'\n'
      elif [ -z "$1" ] && [[ " $SECTIONS " != *" $type:"* ]]; then
        lines+="- $subject ($hash)"$'\n'
      fi
    elif [ -z "$1" ]; then
      lines+="- $subject ($hash)"$'\n'
    fi
  done <<< "$COMMITS"
  if [ -n "$lines" ]; then
    printf '### %s\n\n%s' "$2" "$lines"
  fi
}

# The sections that have commits, with a blank line between them.
CHANGES=""
for ENTRY in $SECTIONS ":Other"; do
  TEXT="$(section "${ENTRY%%:*}" "${ENTRY#*:}")"
  if [ -n "$TEXT" ]; then
    CHANGES+="${CHANGES:+$'\n\n'}$TEXT"
  fi
done

# Fill in the template; {{CHANGES}} stands on a line of its own.
while IFS= read -r LINE || [ -n "$LINE" ]; do
  if [ "$LINE" = "{{CHANGES}}" ]; then
    printf '%s\n' "$CHANGES"
    continue
  fi
  LINE="${LINE//\{\{VERSION\}\}/$VERSION}"
  LINE="${LINE//\{\{DATE\}\}/$DATE}"
  LINE="${LINE//\{\{CHANGELOG_URL\}\}/$CHANGELOG_URL}"
  LINE="${LINE//\{\{REPOSITORY\}\}/$REPOSITORY}"
  printf '%s\n' "$LINE"
done < "$ROOT/.github/release-notes.md"
