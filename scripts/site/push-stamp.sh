#!/usr/bin/env bash
# Pushes the stamp commit that deploy.sh made to the default branch. When the
# branch moved during the deploy, it rebases the stamp commit onto it first:
# the stamp still names the commit that was uploaded, which is already on the
# branch.
#
#   DEFAULT_BRANCH  Default: main.
#
# It needs push access to the branch. On GitHub Actions, that is
# `contents: write`, and a branch rule that lets github-actions[bot] push.
set -euo pipefail

DEFAULT_BRANCH="${DEFAULT_BRANCH:-main}"

git pull --rebase --quiet origin "$DEFAULT_BRANCH"
git push origin "HEAD:$DEFAULT_BRANCH"
