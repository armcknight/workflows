#!/usr/bin/env bash
# Prints the changelog section of a version: the lines under its `## [<version>]`
# (or `## <version>`) header, up to the next `## ` header, with the blank lines
# at the start and the end removed. It prints nothing when there is no such
# section, so that a caller can fall back to other notes.
#
#   VERSION    Required, such as 1.2.3 or 1.2.3-RC1.
#   CHANGELOG  Default: CHANGELOG.md.
#
# It needs only awk, not armcknight/tools, so a runner without the tools cask
# can run it.
set -euo pipefail

: "${VERSION:?Set VERSION.}"
CHANGELOG="${CHANGELOG:-CHANGELOG.md}"

if [ ! -f "$CHANGELOG" ]; then
  exit 0
fi

awk -v version="$VERSION" '
  function is_header(line) { return line ~ /^## / }
  function names_version(line,    rest) {
    rest = substr(line, 4)
    sub(/^\[/, "", rest)
    return index(rest, version) == 1 && substr(rest, length(version) + 1, 1) ~ /^(\]| |$)/
  }
  is_header($0) {
    if (inside) { exit }
    if (names_version($0)) { inside = 1; next }
  }
  inside {
    lines[++n] = $0
  }
  END {
    first = 1; last = n
    while (first <= last && lines[first] ~ /^[[:space:]]*$/) first++
    while (last >= first && lines[last] ~ /^[[:space:]]*$/) last--
    for (i = first; i <= last; i++) print lines[i]
  }
' "$CHANGELOG"
