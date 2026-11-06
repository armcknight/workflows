#!/usr/bin/env bash
# Creates the release on the tap repository that holds a cask's tarball, with
# the notes from the tag's changelog section, then a line that names the
# binary. Without a changelog section, the notes are that line alone, and a
# warning says so: the binaries are built and signed already, so the release
# goes on.
#
#   TAG        The caller's tag, such as 1.2.3. Required.
#   CASK_NAME  Required. The release is <CASK_NAME>-<TAG>.
#   TAP_REPO   owner/name of the tap. Required.
#   ARCHIVE    The tarball to attach. Required.
#   CHANGELOG  The caller's changelog. Default: CHANGELOG.md.
#   GH_TOKEN   A token with contents: write on the tap.
set -euo pipefail
# shellcheck source=SCRIPTDIR/../lib.sh
. "$(dirname "$0")/../lib.sh"

: "${TAG:?Set TAG.}"
: "${CASK_NAME:?Set CASK_NAME.}"
: "${TAP_REPO:?Set TAP_REPO.}"
: "${ARCHIVE:?Set ARCHIVE.}"
CHANGELOG="${CHANGELOG:-CHANGELOG.md}"

binary_line="Binary release for ${CASK_NAME} ${TAG} (aarch64-apple-darwin)."
section=$(VERSION="$TAG" CHANGELOG="$CHANGELOG" "$(dirname "$0")/changelog-notes.sh")
if [ -n "$section" ]; then
  notes=$(printf '%s\n\n%s\n' "$section" "$binary_line")
else
  warning "There is no section for $TAG in $CHANGELOG, so the release on $TAP_REPO has no changelog notes."
  notes="$binary_line"
fi

gh release create "${CASK_NAME}-${TAG}" \
  --repo "$TAP_REPO" \
  --title "${CASK_NAME} ${TAG}" \
  --notes "$notes" \
  "$ARCHIVE"
