#!/usr/bin/env bash
# Checks a Docker build context before anything is sent to the builder — for
# Fly, its remote builder. The whole context is sent, and a `COPY . .` puts all
# of it in a build stage.
#
# - A context outside the repository root is always refused: no ignore file
#   makes it safe, because it can hold other repositories, home-directory
#   files and secrets.
# - A context that reaches beyond the directory this runs in, such as `..` for
#   the repository root, is refused unless one of the given ignore files
#   exists. Without one, files such as `.envrc`, `.env`, `.git` and
#   `worktrees/` would be sent along with the sources.
#
# The repository root is `git rev-parse --show-toplevel` from the current
# directory. Outside a git repository, no context may reach beyond the current
# directory.
#
# Usage: check-build-context.sh <context> [<ignore file>...]
#   <context>      The build context, relative to the current directory.
#   <ignore file>  Files the build would read as its ignore file, such as
#                  `<context>/.dockerignore`. One must exist.
set -euo pipefail

context="${1:?Give the build context.}"
shift

here="$(pwd -P)"
[ -d "$context" ] || { echo "The build context $context is not a directory in $here." >&2; exit 1; }
resolved="$(cd "$context" && pwd -P)"

# The current directory, or one inside it, sends nothing beyond it.
case "$resolved/" in
  "$here/"*) exit 0 ;;
esac

# Never above the repository root.
if ! root="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  echo "The build context $context ($resolved) reaches beyond $here, which is not in a git repository." >&2
  exit 1
fi
root="$(cd "$root" && pwd -P)"
case "$resolved/" in
  "$root/"*) ;;
  *)
    echo "The build context $context ($resolved) is outside the repository root $root. A build context must be the root or a directory in it." >&2
    exit 1
    ;;
esac

for ignore in "$@"; do
  [ -f "$ignore" ] && exit 0
done

{
  echo "The build context $context ($resolved) reaches beyond $here, and it has no ignore file."
  echo "Add a .dockerignore at $resolved that starts with '*' and re-includes only what the image needs,"
  echo "such as '!Package.swift', '!Package.resolved' and the package directories, so that files such as"
  echo ".envrc, .env, .git and worktrees/ are not sent to the builder."
} >&2
exit 1
