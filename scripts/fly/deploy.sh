#!/usr/bin/env bash
# Deploys the current directory to a Fly app with Fly's remote builder, and
# the commit as the GIT_SHA build argument. Run check-tip.sh first.
#
#   APP            The Fly app. Required.
#   CONFIG         The Fly configuration file. Default: fly.toml.
#   DOCKERFILE     The Dockerfile. Default: Dockerfile. A `dockerfile` in
#                  the `[build]` section of CONFIG wins over it.
#   BUILD_CONTEXT  The Docker build context, such as `..` for the repository
#                  root when the image needs a local package there. Default:
#                  the current directory. The `.dockerignore` at its root
#                  applies, unless CONFIG's `[build]` names an `ignorefile`.
#   GIT_SHA        Default: the short commit of HEAD.
#   FLY_API_TOKEN  Read by flyctl. Locally, `fly auth login` does instead.
set -euo pipefail

: "${APP:?Set APP to the Fly app.}"
CONFIG="${CONFIG:-fly.toml}"
DOCKERFILE="${DOCKERFILE:-Dockerfile}"
BUILD_CONTEXT="${BUILD_CONTEXT:-.}"
GIT_SHA="${GIT_SHA:-$(git rev-parse --short HEAD)}"

if [ "$BUILD_CONTEXT" = "." ] && [ "$DOCKERFILE" = "Dockerfile" ]; then
  flyctl deploy --remote-only --app "$APP" --config "$CONFIG" --build-arg GIT_SHA="$GIT_SHA"
  exit 0
fi

# flyctl changes to the directory it is given, and uses it as the build
# context, so the paths relative to this directory are made absolute first.
# A Dockerfile that fly.toml names stays relative to fly.toml.
for file in "$CONFIG" "$DOCKERFILE"; do
  [ -f "$file" ] || { echo "$file does not exist in $PWD." >&2; exit 1; }
done
[ -d "$BUILD_CONTEXT" ] || { echo "The build context $BUILD_CONTEXT is not a directory in $PWD." >&2; exit 1; }

# flyctl reads the ignore file that CONFIG's `[build]` names, relative to
# CONFIG, else the context's `.dockerignore`.
ignorefile="$(sed -n '/^\[build\]/,/^\[/s/^[[:space:]]*ignorefile[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$CONFIG" | head -n 1)"
ignore_files=("$BUILD_CONTEXT/.dockerignore")
[ -n "$ignorefile" ] && ignore_files+=("$(dirname "$CONFIG")/$ignorefile")
"$(dirname "$0")/../docker/check-build-context.sh" "$BUILD_CONTEXT" "${ignore_files[@]}"
config_path="$(cd "$(dirname "$CONFIG")" && pwd)/$(basename "$CONFIG")"
dockerfile_path="$(cd "$(dirname "$DOCKERFILE")" && pwd)/$(basename "$DOCKERFILE")"

flyctl deploy "$BUILD_CONTEXT" --remote-only --app "$APP" \
  --config "$config_path" --dockerfile "$dockerfile_path" \
  --build-arg GIT_SHA="$GIT_SHA"
