#!/usr/bin/env bash
# Builds a static site in the current directory, and checks that the build
# made its output.
#
#   BUILD   The build command, such as `bundle exec jekyll build`,
#           `hugo --minify` or `npm run build`. Empty: a site of plain files,
#           with nothing to build.
#   OUTPUT  The built site, relative to the current directory, such as _site,
#           public or dist. Required.
#
# When there is a package-lock.json and no node_modules, it runs `npm ci`
# first. The other tools must be on PATH already: on GitHub Actions,
# static-site-deploy.yml installs Ruby with the gems, Node or Hugo, from the
# files the site has.
set -euo pipefail
# shellcheck source=SCRIPTDIR/../lib.sh
. "$(dirname "$0")/../lib.sh"

: "${OUTPUT:?Set OUTPUT to the built site, such as _site.}"
BUILD="${BUILD:-}"

if [ -n "$BUILD" ]; then
  if [ -f package-lock.json ] && [ ! -d node_modules ]; then
    npm ci
  fi
  echo "Building: $BUILD"
  bash -c "$BUILD"
fi

if [ ! -d "$OUTPUT" ]; then
  error "There is no $OUTPUT in $(pwd) after the build. Set OUTPUT to the directory that the build writes."
  exit 1
fi
echo "Built $OUTPUT."
