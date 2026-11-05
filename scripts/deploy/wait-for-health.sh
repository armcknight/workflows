#!/usr/bin/env bash
# Waits until a server's health check answers 200, and, with REQUIRE_SHA, has
# the deployed commit in its body.
#
#   URL          The server's URL, such as https://example.com. Required
#                unless APP is set.
#   APP          A Fly app. Without URL, the URL is https://<APP>.fly.dev, and
#                a failure points at the app's logs.
#   HEALTH_PATH  Default: /healthz. A static site's is /DEPLOYED.
#   REQUIRE_SHA  `true` (the default) or `false`.
#   TIMEOUT      Seconds to wait. Default: 180.
#   GIT_SHA      The commit to look for. Default: the short commit of HEAD.
set -uo pipefail
# shellcheck source=SCRIPTDIR/../lib.sh
. "$(dirname "$0")/../lib.sh"

APP="${APP:-}"
URL="${URL:-}"
if [ -z "$URL" ] && [ -z "$APP" ]; then
  error "Set URL, or APP for a Fly app."
  exit 2
fi
HEALTH_PATH="${HEALTH_PATH:-/healthz}"
REQUIRE_SHA="${REQUIRE_SHA:-true}"
TIMEOUT="${TIMEOUT:-180}"
GIT_SHA="${GIT_SHA:-$(git rev-parse --short HEAD)}"

check="${URL:-https://$APP.fly.dev}$HEALTH_PATH"
deadline=$(( $(date +%s) + TIMEOUT ))
while [ "$(date +%s)" -lt "$deadline" ]; do
  if body=$(curl -fsS --max-time 10 "$check" 2>/dev/null); then
    if [ "$REQUIRE_SHA" != "true" ] || printf '%s' "$body" | grep -q "$GIT_SHA"; then
      echo "Deployed $GIT_SHA to ${APP:-$URL}, and $check answers."
      summary "Deployed \`$GIT_SHA\` to \`${APP:-$URL}\`; [$check]($check) answers."
      exit 0
    fi
  fi
  sleep 5
done
hint=""
if [ -n "$APP" ]; then
  hint=" See flyctl logs --app $APP."
fi
if [ "$REQUIRE_SHA" = "true" ]; then
  error "The deploy finished, but $check did not answer with $GIT_SHA in ${TIMEOUT}s.$hint"
else
  error "The deploy finished, but $check did not answer in ${TIMEOUT}s.$hint"
fi
exit 1
