#!/usr/bin/env bash
# Builds the server's Docker image, without pushing it, so that a change that
# breaks the image fails before a deploy. Run it from the server's directory.
#
#   DOCKERFILE         The Dockerfile. Default: Dockerfile.
#   BUILD_CONTEXT      The build context, such as `..` for the repository root
#                      when the image needs a local package there. Default: the
#                      current directory.
#   GIT_SHA            Passed as the GIT_SHA build argument. Default: HEAD.
#   DOCKER_BUILD_ARGS  Extra arguments appended to `docker buildx build`, such
#                      as cache flags.
set -euo pipefail

DOCKERFILE="${DOCKERFILE:-Dockerfile}"
BUILD_CONTEXT="${BUILD_CONTEXT:-.}"
GIT_SHA="${GIT_SHA:-$(git rev-parse HEAD)}"
DOCKER_BUILD_ARGS="${DOCKER_BUILD_ARGS:-}"

# BuildKit reads `<Dockerfile>.dockerignore` beside the Dockerfile, else the
# context's `.dockerignore`.
"$(dirname "$0")/../docker/check-build-context.sh" "$BUILD_CONTEXT" \
  "$DOCKERFILE.dockerignore" "$BUILD_CONTEXT/.dockerignore"

# shellcheck disable=SC2086 # DOCKER_BUILD_ARGS is the caller's extra flags.
docker buildx build \
  --file "$DOCKERFILE" \
  --build-arg GIT_SHA="$GIT_SHA" \
  $DOCKER_BUILD_ARGS \
  "$BUILD_CONTEXT"
